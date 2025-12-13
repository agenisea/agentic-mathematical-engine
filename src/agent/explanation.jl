"""
Explanation generation for agent reasoning.
"""

"""
    generate_explanation(plan::Plan, result, ctx::AgentContext) -> Explanation

Generate a complete explanation of the agent's reasoning.
"""
function generate_explanation(plan::Plan, result, ctx::AgentContext)::Explanation
    # Generate summary
    summary = generate_summary(plan, result, ctx)

    # Generate reasoning steps
    steps = generate_reasoning_steps(plan, ctx)

    # Extract key results
    key_results = extract_key_results(plan, ctx)

    # Get assumptions
    assumptions = get_assumptions(ctx.memory)

    # Determine confidence factors
    confidence_factors = determine_confidence_factors(ctx)

    # Suggest alternatives
    alternatives = suggest_alternatives(plan, ctx)

    # Collect references
    references = collect_references(ctx)

    return Explanation(
        summary,
        steps,
        key_results,
        assumptions,
        confidence_factors,
        alternatives,
        references
    )
end

"""Generate a one-line summary of the result."""
function generate_summary(plan::Plan, result, ctx::AgentContext)::String
    if result === nothing
        return "Unable to complete the requested computation."
    end

    # Based on plan status
    if plan.status == COMPLETED
        goal_count = length(plan.goals)
        return "Successfully completed $goal_count computational steps with $(round(ctx.confidence * 100, digits=0))% confidence."
    elseif plan.status == FAILED
        return "Computation failed after $(plan.revisions) revision attempts."
    else
        completed = count(g -> g.status == COMPLETED, plan.goals)
        total = length(plan.goals)
        return "Partial result: completed $completed of $total steps."
    end
end

"""Generate reasoning steps from plan execution."""
function generate_reasoning_steps(plan::Plan, ctx::AgentContext)::Vector{Step}
    steps = Step[]

    for (i, goal) in enumerate(plan.goals)
        if goal.status == COMPLETED || goal.status == FAILED

            # Find tool invocations for this goal
            tool_used = nothing
            input_summary = ""
            output_summary = ""
            duration = 0

            for inv in ctx.tool_invocations
                # Match based on timing/goal (simplified matching)
                tool_used = inv.tool
                input_summary = summarize_inputs(inv.inputs)
                output_summary = summarize_output(inv.output)
                duration = inv.execution_time_ms
                break  # Use first matching invocation
            end

            # Generate reasoning
            reasoning = generate_step_reasoning(goal, tool_used)

            confidence = goal.status == COMPLETED ? 0.9 : 0.3

            push!(steps, Step(
                i,
                goal.description,
                tool_used,
                input_summary,
                output_summary,
                reasoning,
                confidence,
                duration
            ))
        end
    end

    return steps
end

"""Summarize tool inputs."""
function summarize_inputs(inputs::Dict{Symbol, Any})::String
    if isempty(inputs)
        return "(no inputs)"
    end

    parts = String[]
    for (k, v) in inputs
        v_str = string(v)
        if length(v_str) > 50
            v_str = v_str[1:47] * "..."
        end
        push!(parts, "$k=$v_str")
    end

    summary = join(parts, ", ")
    if length(summary) > 100
        return summary[1:97] * "..."
    end
    return summary
end

"""Summarize tool output."""
function summarize_output(output)::String
    if output === nothing
        return "(no output)"
    end

    str = string(output)
    if length(str) > 100
        return str[1:97] * "..."
    end
    return str
end

"""Generate reasoning for a step."""
function generate_step_reasoning(goal::Goal, tool_used::Union{Symbol, Nothing})::String
    if tool_used === nothing
        return "Processed goal: $(goal.description)"
    end

    # Tool-specific reasoning templates
    reasoning_templates = Dict(
        :get_ephemeris => "Retrieved planetary position data to establish the geometric configuration for trajectory computation.",
        :hohmann_transfer => "Applied the Hohmann transfer formula to compute the minimum-energy transfer orbit parameters.",
        :delta_v_budget => "Summed all maneuver delta-v requirements to establish the total propulsion budget.",
        :eigenvalues => "Computed eigenvalues of the linearized system to determine stability characteristics.",
        :jacobian => "Evaluated the Jacobian matrix at the equilibrium point to linearize the nonlinear dynamics.",
        :differentiate => "Applied differentiation rules to compute the derivative.",
        :integrate => "Applied integration techniques to find the antiderivative.",
        :simplify => "Applied algebraic simplification rules to reduce the expression.",
        :solve_equation => "Applied equation solving techniques to find the solution set.",
        :solve_ode => "Used numerical integration to solve the differential equation.",
        :check_units => "Verified dimensional consistency of the result.",
        :check_conservation => "Verified that conserved quantities remain constant.",
        :numerical_verify => "Cross-checked symbolic results with numerical evaluation.",
    )

    return get(reasoning_templates, tool_used, "Used $(tool_used) to complete this step.")
end

"""Extract key results from plan."""
function extract_key_results(plan::Plan, ctx::AgentContext)::Dict{String, Any}
    results = Dict{String, Any}()

    for goal in plan.goals
        if goal.status == COMPLETED && goal.result !== nothing
            # Clean up the key name
            key = titlecase(replace(goal.description, r"[^a-zA-Z0-9\s]" => ""))
            results[key] = goal.result
        end
    end

    return results
end

"""Determine factors affecting confidence."""
function determine_confidence_factors(ctx::AgentContext)::Vector{String}
    factors = String[]

    # Verification results
    passed = count(v -> v.passed, ctx.verification_results)
    failed = count(v -> !v.passed, ctx.verification_results)

    if passed > 0
        push!(factors, "Passed $passed verification checks")
    end
    if failed > 0
        push!(factors, "Failed $failed verification checks (reduces confidence)")
    end

    # Tool success rate
    successful = count(inv -> inv.success, ctx.tool_invocations)
    total = length(ctx.tool_invocations)
    if total > 0
        rate = round(successful / total * 100, digits=0)
        push!(factors, "Tool success rate: $(rate)%")
    end

    # Backtracking
    if ctx.memory.backtrack_count > 0
        push!(factors, "Required $(ctx.memory.backtrack_count) backtracking steps")
    end

    # Assumptions
    assumption_count = length(ctx.memory.assumptions)
    if assumption_count > 0
        push!(factors, "Made $assumption_count assumptions")
    end

    return factors
end

"""Suggest alternative approaches."""
function suggest_alternatives(plan::Plan, ctx::AgentContext)::Vector{String}
    alternatives = String[]

    # Based on intent type (from first goal)
    if !isempty(plan.goals)
        goal_desc = lowercase(plan.goals[1].description)

        if occursin("hohmann", goal_desc) || occursin("transfer", goal_desc)
            push!(alternatives, "Bi-elliptic transfer (may save fuel for large orbit ratios)")
            push!(alternatives, "Low-thrust spiral trajectory (for electric propulsion)")
            push!(alternatives, "Gravity assist trajectory (if time permits)")
        end

        if occursin("eigenvalue", goal_desc) || occursin("stability", goal_desc)
            push!(alternatives, "Lyapunov analysis for nonlinear stability")
            push!(alternatives, "Floquet analysis for periodic systems")
        end

        if occursin("numerical", goal_desc)
            push!(alternatives, "Try different numerical solver (implicit vs explicit)")
            push!(alternatives, "Increase resolution or decrease tolerance")
        end
    end

    return alternatives
end

"""Collect references used."""
function collect_references(ctx::AgentContext)::Vector{String}
    references = String[]

    # Check for reference values used in verification
    for v in ctx.verification_results
        if v.method == :reference && occursin("(", v.details)
            # Extract source from details
            m = match(r"\(([^)]+)\)", v.details)
            if m !== nothing
                push!(references, m.captures[1])
            end
        end
    end

    # Add standard references based on tools used
    tools_used = Set(inv.tool for inv in ctx.tool_invocations)

    if :get_ephemeris in tools_used
        push!(references, "JPL Horizons Ephemeris System")
    end
    if :hohmann_transfer in tools_used || :lambert_problem in tools_used
        push!(references, "Battin, R. - An Introduction to the Mathematics and Methods of Astrodynamics")
    end
    if :eigenvalues in tools_used || :jacobian in tools_used
        push!(references, "Strogatz, S. - Nonlinear Dynamics and Chaos")
    end

    return unique(references)
end

"""
    format_explanation(expl::Explanation) -> String

Format explanation as a readable string.
"""
function format_explanation(expl::Explanation)::String
    lines = String[]

    push!(lines, "## Summary")
    push!(lines, expl.summary)
    push!(lines, "")

    if !isempty(expl.reasoning_steps)
        push!(lines, "## Reasoning Steps")
        for step in expl.reasoning_steps
            push!(lines, "### Step $(step.number): $(step.description)")
            push!(lines, step.reasoning)
            if step.tool_used !== nothing
                push!(lines, "*Used tool: `$(step.tool_used)`*")
            end
            push!(lines, "**Result:** $(step.output_summary)")
            push!(lines, "")
        end
    end

    if !isempty(expl.key_results)
        push!(lines, "## Key Results")
        for (k, v) in expl.key_results
            push!(lines, "- **$k:** $v")
        end
        push!(lines, "")
    end

    if !isempty(expl.assumptions)
        push!(lines, "## Assumptions")
        for a in expl.assumptions
            push!(lines, "- $a")
        end
        push!(lines, "")
    end

    if !isempty(expl.confidence_factors)
        push!(lines, "## Confidence Assessment")
        for f in expl.confidence_factors
            push!(lines, "- $f")
        end
        push!(lines, "")
    end

    if !isempty(expl.alternative_approaches)
        push!(lines, "## Alternative Approaches")
        for a in expl.alternative_approaches
            push!(lines, "- $a")
        end
        push!(lines, "")
    end

    if !isempty(expl.references)
        push!(lines, "## References")
        for r in expl.references
            push!(lines, "- $r")
        end
    end

    return join(lines, "\n")
end
