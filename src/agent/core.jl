"""
Core agent loop implementation.
"""

"""
    agent_loop(query::String, ctx::AgentContext) -> AgentResponse

Main agent reasoning loop.
"""
function agent_loop(query::String, ctx::AgentContext)::AgentResponse
    start_time = time_ns()

    try
        # 1. UNDERSTAND - Parse the user's intent
        intent = understand(query, ctx)
        ctx.memory.current_goal = nothing

        # 2. PLAN - Create execution plan
        plan = create_plan(intent, ctx)
        ctx.current_plan = plan
        ready!(plan)

        # 3. EXECUTE - Work through the plan
        start_execution!(plan)

        while !is_complete(plan) && !has_failed(plan)
            # Check limits
            if tool_limit_exceeded(ctx)
                fail!(plan)
                break
            end
            if timeout_exceeded(ctx)
                fail!(plan)
                break
            end

            # Get next goal
            goal = next_goal(plan)
            if goal === nothing
                if !is_complete(plan)
                    # Stuck - try replanning
                    if !try_replan!(plan, ctx)
                        fail!(plan)
                    end
                end
                continue
            end

            # Execute the goal
            ctx.memory.current_goal = goal
            start!(goal)

            result = execute_goal(goal, ctx)

            if result.success
                # Verify the result
                verification = verify_goal_result(result.value, goal, ctx)

                if verification.passed
                    complete!(goal, result.value)
                    remember!(ctx.memory, Symbol(string(goal.id)), result.value, verified=true)
                    advance!(plan)
                else
                    # Verification failed - try to replan
                    if !try_replan!(plan, ctx, verification)
                        fail!(goal, "Verification failed: $(verification.details)")
                    end
                end
            else
                # Execution failed
                if goal.attempts < goal.max_attempts
                    fail!(goal, result.error)
                    # Goal will retry
                else
                    # Max attempts reached - try replanning
                    if !try_replan!(plan, ctx)
                        fail!(goal, result.error)
                    end
                end
            end
        end

        # 4. SYNTHESIZE - Combine results
        if is_complete(plan)
            complete!(plan)
            final_result = synthesize_results(plan, ctx)
        else
            final_result = partial_result(plan, ctx)
        end

        # 5. EXPLAIN - Generate reasoning trace
        explanation = generate_explanation(plan, final_result, ctx)

        elapsed_ms = Int((time_ns() - start_time) ÷ 1_000_000)

        return AgentResponse(
            final_result,
            explanation,
            ctx.confidence,
            ctx.tool_invocations,
            ctx.verification_results,
            elapsed_ms,
            ctx.session_id
        )

    catch e
        # Handle unexpected errors
        elapsed_ms = Int((time_ns() - start_time) ÷ 1_000_000)
        error_explanation = Explanation("Error: $(string(e))")

        return AgentResponse(
            nothing,
            error_explanation,
            0.0,
            ctx.tool_invocations,
            ctx.verification_results,
            elapsed_ms,
            ctx.session_id
        )
    end
end

"""Result of goal execution."""
struct GoalExecutionResult
    success::Bool
    value::Any
    error::String
end

GoalExecutionResult(value) = GoalExecutionResult(true, value, "")
GoalExecutionResult(error::String) = GoalExecutionResult(false, nothing, error)

"""Execute a single goal."""
function execute_goal(goal::Goal, ctx::AgentContext)::GoalExecutionResult
    try
        # Select tools for this goal
        tools = select_tools_for_goal(goal, ctx)

        if isempty(tools)
            return GoalExecutionResult("No suitable tools found for goal: $(goal.description)")
        end

        # Execute with the primary tool
        tool = first(tools)
        result = execute_with_tool(tool, goal, ctx)

        return GoalExecutionResult(result)

    catch e
        return GoalExecutionResult("Execution error: $(string(e))")
    end
end

"""Try to replan after a failure."""
function try_replan!(plan::Plan, ctx::AgentContext, feedback=nothing)::Bool
    if !begin_replanning!(plan)
        return false  # Max revisions reached
    end

    # Generate revised plan
    success = revise_plan!(plan, ctx, feedback)

    if success
        finish_replanning!(plan)
    else
        fail!(plan)
    end

    return success
end

"""Synthesize results from completed plan."""
function synthesize_results(plan::Plan, ctx::AgentContext)
    results = Dict{Symbol, Any}()

    for goal in plan.goals
        if goal.status == COMPLETED && goal.result !== nothing
            results[Symbol(goal.description)] = goal.result
        end
    end

    # If only one result, return it directly
    if length(results) == 1
        return first(values(results))
    end

    return results
end

"""Get partial results from incomplete plan."""
function partial_result(plan::Plan, ctx::AgentContext)
    completed = filter(g -> g.status == COMPLETED, plan.goals)

    if isempty(completed)
        return nothing
    end

    # Return what we have
    results = Dict{String, Any}()
    for goal in completed
        results[goal.description] = goal.result
    end

    return (
        partial = true,
        completed_goals = length(completed),
        total_goals = length(plan.goals),
        results = results
    )
end
