"""
Supervisor orchestrator for the multi-agent LLM pipeline.
Coordinates agent execution, handles failures, and manages state.
"""

module Supervisor

using UUIDs
using Dates

# Import from parent module
using ..AgenticMathematicalEngine: AgentRole, EventType, PipelineStatus, PipelineConfig,
    StructuredIntent, PlannedGoals, GoalNode, VerificationVerdict,
    ToolCallSpec, GeneratedExplanation, FailureRecord,
    LLMConfig, LLMResponse, ChatMessage, PipelineEvent,
    IntentType, GoalType, Goal, Plan, Intent,
    AgentResponse, Explanation, VerificationResult, WorkingMemory,
    INTERPRETER, PLANNER, EXECUTOR, VERIFIER, EXPLAINER, SUPERVISOR,
    PIPELINE_INIT, PIPELINE_INTERPRETING, PIPELINE_PLANNING,
    PIPELINE_EXECUTING, PIPELINE_VERIFYING, PIPELINE_EXPLAINING,
    PIPELINE_DONE, PIPELINE_ERROR,
    COMPUTE, VERIFY,
    default_pipeline_config,
    EventChannel, emit!, subscribe, close_event_bus!,
    emit_pipeline_start!, emit_pipeline_complete!, emit_pipeline_failed!,
    emit_agent_start!, emit_agent_thinking!, emit_agent_complete!, emit_agent_failed!,
    emit_goal_start!, emit_goal_progress!, emit_goal_complete!, emit_goal_failed!,
    emit_verify!, emit_plan_generated!, emit_replan!,
    TOOL_REGISTRY, get_tool, ToolDefinition

using ..OllamaClient: chat, chat_with_events, is_available, build_messages

using ..Prompts: load_system_prompt, build_interpreter_prompt, build_planner_prompt,
    build_executor_prompt, build_verifier_prompt, build_explainer_prompt

using ..ResponseParser: parse_intent, parse_plan, parse_tool_call, parse_verdict,
    parse_explanation, ParseError

using ..Resilience: CircuitBreakerRegistry, can_execute, record_success!, record_failure!

using ..Budget: TokenBudget, can_spend, spend!, remaining, reset!

using ..Fallback: fallback_interpret, fallback_plan, fallback_verify, fallback_explain,
    FallbackMode, should_use_fallback, FALLBACK_NONE, FALLBACK_FULL

using ..Parallel: ParallelConfig, ParallelExecutor, GoalTracker, ThreadSafeMemory,
    execute_parallel!, can_parallelize, get_ready_goals, build_parallel_batches,
    mark_complete!, mark_failed!, set_verification!, snapshot, to_dict,
    get_status, get_error, get_verification, get_all_verifications,
    GoalExecutionStatus,
    GOAL_PENDING, GOAL_READY, GOAL_RUNNING, GOAL_COMPLETED, GOAL_FAILED, GOAL_CANCELLED

export run_pipeline, PipelineState, SupervisorConfig

"""
    SupervisorConfig

Configuration for the supervisor.
"""
struct SupervisorConfig
    pipeline_config::PipelineConfig
    event_bus::EventChannel
    circuit_breakers::CircuitBreakerRegistry
    token_budget::TokenBudget
    enable_streaming::Bool
end

function SupervisorConfig(;
    pipeline_config::PipelineConfig=default_pipeline_config(),
    enable_streaming::Bool=true
)
    event_bus = EventChannel()
    circuit_breakers = CircuitBreakerRegistry(event_bus=event_bus)
    token_budget = TokenBudget(event_bus=event_bus)

    SupervisorConfig(
        pipeline_config,
        event_bus,
        circuit_breakers,
        token_budget,
        enable_streaming
    )
end

"""
    PipelineState

Mutable state for a pipeline execution.
"""
mutable struct PipelineState
    session_id::UUID
    query::String
    status::PipelineStatus
    start_time::DateTime

    # Agent outputs
    intent::Union{StructuredIntent, Nothing}
    plan::Union{PlannedGoals, Nothing}
    working_memory::Dict{UUID, Any}
    verification_results::Dict{UUID, VerificationVerdict}
    explanation::Union{GeneratedExplanation, Nothing}

    # Execution tracking
    execution_trace::Vector{Dict{Symbol, Any}}
    failure_history::Vector{FailureRecord}
    current_goal_index::Int
    replan_count::Int

    # Metrics
    total_llm_calls::Int
    total_tokens_used::Int

    function PipelineState(query::String)
        new(
            uuid4(),
            query,
            PIPELINE_INIT,
            now(),
            nothing,
            nothing,
            Dict{UUID, Any}(),
            Dict{UUID, VerificationVerdict}(),
            nothing,
            Dict{Symbol, Any}[],
            FailureRecord[],
            0,
            0,
            0,
            0
        )
    end
end

#=============================================================================
  Main Pipeline Execution
=============================================================================#

"""
Run the complete LLM pipeline.
Returns (AgentResponse, EventChannel) for result and event subscription.
"""
function run_pipeline(
    query::String;
    config::SupervisorConfig=SupervisorConfig()
)::Tuple{AgentResponse, EventChannel}

    state = PipelineState(query)
    bus = config.event_bus

    # Emit pipeline start
    emit_pipeline_start!(bus, state.session_id, query)

    try
        # Check LLM availability
        llm_config = LLMConfig(
            base_url=config.pipeline_config.ollama_base_url,
            model=config.pipeline_config.default_model
        )

        llm_available = is_available(llm_config)
        if !llm_available
            emit_agent_thinking!(bus, SUPERVISOR, "LLM not available, using fallback mode")
        end

        # 1. INTERPRET
        state.status = PIPELINE_INTERPRETING
        state.intent = run_interpreter(state, config, llm_config, llm_available)

        # Check for clarification needed
        if state.intent.clarification_needed !== nothing
            # Return early with clarification request
            response = build_clarification_response(state)
            emit_pipeline_complete!(bus, state.session_id, 0.0)
            return (response, bus)
        end

        # 2. PLAN
        state.status = PIPELINE_PLANNING
        state.plan = run_planner(state, config, llm_config, llm_available)

        # 3. EXECUTE + VERIFY loop
        state.status = PIPELINE_EXECUTING
        run_execution_loop!(state, config, llm_config, llm_available)

        # 4. EXPLAIN
        state.status = PIPELINE_EXPLAINING
        state.explanation = run_explainer(state, config, llm_config, llm_available)

        # Build final response
        state.status = PIPELINE_DONE
        response = build_response(state)

        emit_pipeline_complete!(bus, state.session_id, response.confidence)
        return (response, bus)

    catch e
        state.status = PIPELINE_ERROR
        emit_pipeline_failed!(bus, state.session_id, string(e))

        # Return error response
        response = build_error_response(state, e)
        return (response, bus)
    end
end

#=============================================================================
  Agent Runners
=============================================================================#

"""Run the interpreter agent."""
function run_interpreter(
    state::PipelineState,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)::StructuredIntent

    bus = config.event_bus
    emit_agent_start!(bus, INTERPRETER, state.query, progress=0.1)

    # Check if fallback needed
    fallback_mode = should_use_fallback(
        INTERPRETER,
        circuit_open=!can_execute(config.circuit_breakers, INTERPRETER),
        budget_exceeded=!can_spend(config.token_budget, INTERPRETER, 1000),
        llm_available=llm_available
    )

    if fallback_mode == FALLBACK_FULL
        emit_agent_thinking!(bus, INTERPRETER, "Using keyword-based fallback")
        intent = fallback_interpret(state.query)
        emit_agent_complete!(bus, INTERPRETER,
            "Intent: $(intent.intent_type) (fallback)",
            progress=0.2,
            data=Dict{Symbol,Any}(:fallback => true))
        return intent
    end

    # Build prompt
    system_prompt = load_system_prompt(INTERPRETER)
    user_content = build_interpreter_prompt(state.query)
    messages = build_messages(system_prompt, user_content)

    # Call LLM
    emit_agent_thinking!(bus, INTERPRETER, "Analyzing query...")

    response = if config.enable_streaming
        chat_with_events(llm_config, messages, bus, INTERPRETER)
    else
        chat(llm_config, messages)
    end

    if !response.success
        record_failure!(config.circuit_breakers, INTERPRETER)
        emit_agent_failed!(bus, INTERPRETER, response.error)
        # Fallback
        return fallback_interpret(state.query)
    end

    # Parse response
    try
        intent = parse_intent(response.content)
        record_success!(config.circuit_breakers, INTERPRETER)
        spend!(config.token_budget, INTERPRETER,
            response.prompt_tokens + response.completion_tokens)
        state.total_llm_calls += 1
        state.total_tokens_used += response.prompt_tokens + response.completion_tokens

        emit_agent_complete!(bus, INTERPRETER,
            "Intent: $(intent.intent_type) ($(round(intent.confidence * 100))%)",
            progress=0.2,
            data=Dict{Symbol,Any}(:intent_type => intent.intent_type,
                                   :confidence => intent.confidence))
        return intent

    catch e
        record_failure!(config.circuit_breakers, INTERPRETER)
        emit_agent_failed!(bus, INTERPRETER, "Parse error: $(e)")
        return fallback_interpret(state.query)
    end
end

"""Run the planner agent."""
function run_planner(
    state::PipelineState,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)::PlannedGoals

    bus = config.event_bus
    emit_agent_start!(bus, PLANNER, string(state.intent.intent_type), progress=0.2)

    # Check fallback
    fallback_mode = should_use_fallback(
        PLANNER,
        circuit_open=!can_execute(config.circuit_breakers, PLANNER),
        budget_exceeded=!can_spend(config.token_budget, PLANNER, 2000),
        llm_available=llm_available
    )

    if fallback_mode == FALLBACK_FULL
        emit_agent_thinking!(bus, PLANNER, "Using template-based fallback")
        plan = fallback_plan(state.intent)
        emit_plan_generated!(bus, length(plan.goals), plan.strategy)
        return plan
    end

    # Build prompt with tool catalog and knowledge
    system_prompt = load_system_prompt(PLANNER)

    # Simplified tool catalog and knowledge for now
    intent_dict = Dict{Symbol, Any}(
        :intent_type => string(state.intent.intent_type),
        :confidence => state.intent.confidence,
        :entities => state.intent.entities,
        :constraints => state.intent.constraints
    )

    tool_catalog = Vector{Dict{Symbol, Any}}()  # Would be populated from registry
    knowledge = Dict{Symbol, Any}()  # Would be populated from knowledge base

    failures = [Dict{Symbol, Any}(
        :goal_id => string(f.goal_id),
        :error => f.error_message
    ) for f in state.failure_history]

    user_content = build_planner_prompt(intent_dict, tool_catalog, knowledge,
        previous_failures=failures)
    messages = build_messages(system_prompt, user_content)

    emit_agent_thinking!(bus, PLANNER, "Decomposing problem...")

    response = if config.enable_streaming
        chat_with_events(llm_config, messages, bus, PLANNER)
    else
        chat(llm_config, messages)
    end

    if !response.success
        record_failure!(config.circuit_breakers, PLANNER)
        emit_agent_failed!(bus, PLANNER, response.error)
        return fallback_plan(state.intent)
    end

    try
        plan = parse_plan(response.content)
        record_success!(config.circuit_breakers, PLANNER)
        spend!(config.token_budget, PLANNER,
            response.prompt_tokens + response.completion_tokens)
        state.total_llm_calls += 1
        state.total_tokens_used += response.prompt_tokens + response.completion_tokens

        emit_plan_generated!(bus, length(plan.goals), plan.strategy)
        return plan

    catch e
        record_failure!(config.circuit_breakers, PLANNER)
        emit_agent_failed!(bus, PLANNER, "Parse error: $(e)")
        return fallback_plan(state.intent)
    end
end

"""Run the execution loop (executor + verifier per goal)."""
function run_execution_loop!(
    state::PipelineState,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)
    pipeline_config = config.pipeline_config
    goals = state.plan.goals

    # Check if parallel execution is enabled and beneficial
    use_parallel = pipeline_config.enable_parallel_execution &&
                   length(goals) > 1 &&
                   can_parallelize(goals)

    if use_parallel
        # Count parallelizable goals
        batches = build_parallel_batches(goals)
        max_parallel = maximum(length(b) for b in batches)
        emit_agent_thinking!(config.event_bus, SUPERVISOR,
            "Using PARALLEL execution: $(length(goals)) goals in $(length(batches)) batches (max $max_parallel concurrent)")
        run_parallel_execution_loop!(state, config, llm_config, llm_available)
    else
        reason = if !pipeline_config.enable_parallel_execution
            "parallel execution disabled"
        elseif length(goals) <= 1
            "only $(length(goals)) goal(s)"
        else
            "goals have sequential dependencies"
        end
        emit_agent_thinking!(config.event_bus, SUPERVISOR,
            "Using SEQUENTIAL execution: $reason")
        run_sequential_execution_loop!(state, config, llm_config, llm_available)
    end
end

"""Run goals in parallel using DAG-based scheduling."""
function run_parallel_execution_loop!(
    state::PipelineState,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)
    bus = config.event_bus
    goals = state.plan.goals
    pipeline_config = config.pipeline_config

    # Create parallel executor with config
    parallel_config = ParallelConfig(
        max_concurrent_goals=pipeline_config.max_concurrent_goals,
        enable_parallel_verification=pipeline_config.enable_parallel_verification,
        batch_size=pipeline_config.parallel_batch_size
    )

    executor = ParallelExecutor(config=parallel_config, event_bus=bus)
    tracker = GoalTracker(goals)

    # Define execution function that captures our context
    function execute_fn(goal::GoalNode, memory_snapshot::Dict{UUID, Any})
        # Temporarily update working memory for this goal's execution
        old_memory = copy(state.working_memory)
        merge!(state.working_memory, memory_snapshot)

        result = execute_goal(state, goal, config, llm_config, llm_available)

        # Restore memory (parallel execution handles its own memory)
        state.working_memory = old_memory

        return result
    end

    # Define verification function
    function verify_fn(goal::GoalNode, result)
        if goal.type == VERIFY || goal.verification_type !== nothing
            return verify_result(state, goal, result, config, llm_config, llm_available)
        end
        return nothing
    end

    # Execute in parallel
    success = execute_parallel!(executor, tracker, execute_fn, verify_fn=verify_fn)

    # Copy results back to state
    for goal in goals
        result = get(tracker.results, goal.id, nothing)
        if result !== nothing
            state.working_memory[goal.id] = result
        end

        # Copy verification results
        verification = get_verification(tracker, goal.id)
        if verification !== nothing
            state.verification_results[goal.id] = verification
        end

        # Record in execution trace
        push!(state.execution_trace, Dict{Symbol, Any}(
            :goal_id => goal.id,
            :goal => goal.description,
            :tool => goal.tool_hint,
            :result => result,
            :verification => get(state.verification_results, goal.id, nothing),
            :parallel => true
        ))
    end

    # Handle failures and potential replanning
    if !success
        # Find failed goals
        for goal in goals
            if get_status(tracker, goal.id) == GOAL_FAILED
                error_msg = get_error(tracker, goal.id)
                if error_msg === nothing
                    error_msg = "Unknown error"
                end

                if state.replan_count < pipeline_config.max_replans
                    emit_replan!(bus, goal.id, error_msg)
                    state.replan_count += 1

                    push!(state.failure_history, FailureRecord(
                        goal.id, EXECUTOR, :execution_failed,
                        error_msg, state.replan_count
                    ))

                    # Replan and restart
                    state.plan = run_planner(state, config, llm_config, llm_available)
                    return run_execution_loop!(state, config, llm_config, llm_available)
                end
            end
        end
    end

    # Check verification failures
    for (goal_id, verdict) in state.verification_results
        if verdict.status == :FAIL && verdict.recommendation == :REPLAN
            if state.replan_count < pipeline_config.max_replans
                emit_replan!(bus, goal_id, join(verdict.issues, "; "))
                state.replan_count += 1

                push!(state.failure_history, FailureRecord(
                    goal_id, VERIFIER, :verification_failed,
                    join(verdict.issues, "; "), state.replan_count
                ))

                state.plan = run_planner(state, config, llm_config, llm_available)
                return run_execution_loop!(state, config, llm_config, llm_available)
            end
        end
    end
end

"""Run goals sequentially (original behavior)."""
function run_sequential_execution_loop!(
    state::PipelineState,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)
    bus = config.event_bus
    goals = state.plan.goals
    total_goals = length(goals)

    for (i, goal) in enumerate(goals)
        state.current_goal_index = i

        emit_goal_start!(bus, goal.id, goal.description, i, total_goals)

        # Execute goal
        result = execute_goal(state, goal, config, llm_config, llm_available)

        if result === nothing
            emit_goal_failed!(bus, goal.id, "Execution failed")

            # Check if we should replan
            if state.replan_count < config.pipeline_config.max_replans
                emit_replan!(bus, goal.id, "Execution failure")
                state.replan_count += 1

                # Record failure for replanning
                push!(state.failure_history, FailureRecord(
                    goal.id, EXECUTOR, :execution_failed,
                    "Goal execution failed", state.replan_count
                ))

                # Replan and restart
                state.plan = run_planner(state, config, llm_config, llm_available)
                return run_execution_loop!(state, config, llm_config, llm_available)
            end
            continue
        end

        # Store result
        state.working_memory[goal.id] = result

        # Verify if needed
        if goal.type == VERIFY || goal.verification_type !== nothing
            emit_agent_start!(bus, VERIFIER, "Verifying result", progress=nothing)

            verdict = verify_result(state, goal, result, config, llm_config, llm_available)
            state.verification_results[goal.id] = verdict

            emit_verify!(bus, goal.id, verdict.status, verdict.confidence,
                "$(verdict.status): $(verdict.recommendation)")

            if verdict.status == :FAIL && verdict.recommendation == :REPLAN
                if state.replan_count < config.pipeline_config.max_replans
                    emit_replan!(bus, goal.id, join(verdict.issues, "; "))
                    state.replan_count += 1

                    push!(state.failure_history, FailureRecord(
                        goal.id, VERIFIER, :verification_failed,
                        join(verdict.issues, "; "), state.replan_count
                    ))

                    state.plan = run_planner(state, config, llm_config, llm_available)
                    return run_execution_loop!(state, config, llm_config, llm_available)
                end
            end
        end

        # Record in trace
        push!(state.execution_trace, Dict{Symbol, Any}(
            :goal_id => goal.id,
            :goal => goal.description,
            :tool => goal.tool_hint,
            :result => result,
            :verification => get(state.verification_results, goal.id, nothing)
        ))

        emit_goal_complete!(bus, goal.id, summarize_result(result))
        emit_goal_progress!(bus, goal.id, i, total_goals, result)
    end
end

"""
Execute a tool directly using the tool registry.
Extracts parameters from goal description and entities.
"""
function execute_tool_directly(
    tool_name::Symbol,
    goal::GoalNode,
    state::PipelineState,
    bus::EventChannel
)::Dict{Symbol, Any}
    # Get tool from registry
    tool = get_tool(TOOL_REGISTRY, tool_name)

    if tool === nothing
        return Dict{Symbol, Any}(
            :computed => false,
            :error => "Tool not found: $tool_name",
            :tool => tool_name
        )
    end

    # Build inputs from goal description and working memory
    inputs = extract_tool_inputs(tool, goal, state)

    emit_agent_thinking!(bus, EXECUTOR, "Executing $(tool_name) with $(length(inputs)) parameters...")

    try
        # Execute the tool
        result = tool.implementation(inputs)

        return Dict{Symbol, Any}(
            :computed => true,
            :tool => tool_name,
            :result => result,
            :parameters => inputs,
            :goal => goal.description
        )
    catch e
        return Dict{Symbol, Any}(
            :computed => false,
            :tool => tool_name,
            :error => string(e),
            :parameters => inputs
        )
    end
end

"""
Extract tool inputs from goal description and working memory.
Uses pattern matching to find expressions, variables, etc.
"""
function extract_tool_inputs(
    tool::ToolDefinition,
    goal::GoalNode,
    state::PipelineState
)::Dict{Symbol, Any}
    inputs = Dict{Symbol, Any}()
    desc = goal.description

    # Check working memory first for any stored values
    for (key, value) in state.working_memory
        key_sym = Symbol(string(key))
        inputs[key_sym] = value
    end

    # Extract based on tool type
    if tool.name == :differentiate
        # Extract expression from goal description
        expr = extract_expression(desc)
        if expr !== nothing
            inputs[:expr] = expr
        end
        # Default variable is x
        inputs[:variable] = :x
        inputs[:order] = 1

    elseif tool.name == :integrate
        expr = extract_expression(desc)
        if expr !== nothing
            inputs[:expr] = expr
        end
        inputs[:variable] = :x

    elseif tool.name == :simplify
        expr = extract_expression(desc)
        if expr !== nothing
            inputs[:expr] = expr
        end

    elseif tool.name == :solve_equation
        # Would parse equations from description
        inputs[:equations] = []
        inputs[:variables] = [:x]

    elseif tool.name == :eigenvalues || tool.name == :jacobian
        # Would need matrix from working memory or description
        if !haskey(inputs, :matrix)
            inputs[:matrix] = [1.0 0.0; 0.0 1.0]  # Default identity
        end

    elseif tool.name == :stability_analysis
        # Pass goal description for analysis
        inputs[:goal_description] = desc

        # Try to extract fixed point from description
        fp_patterns = [
            r"x\s*=\s*(-?\d+(?:\.\d+)?)",
            r"x\s*=\s*(-?\d+)",
            r"fixed point\s+x\s*=\s*(-?\d+(?:\.\d+)?)",
        ]
        for pattern in fp_patterns
            m = match(pattern, desc)
            if m !== nothing
                inputs[:fixed_point] = parse(Float64, m.captures[1])
                break
            end
        end

    elseif tool.name == :orbital_velocity
        # Pass goal description for altitude extraction
        inputs[:goal_description] = desc

        # Try to extract altitude from description
        alt_patterns = [
            r"(\d+(?:\.\d+)?)\s*km",
            r"altitude.*?(\d+(?:\.\d+)?)",
        ]
        for pattern in alt_patterns
            m = match(pattern, lowercase(desc))
            if m !== nothing
                inputs[:altitude] = parse(Float64, m.captures[1])
                break
            end
        end

        # Default to Earth
        inputs[:body] = :Earth
    end

    return inputs
end

"""
Extract a mathematical expression from text.
Handles formats like 'x³ + 2x²' or 'x^3 + 2*x^2'.
"""
function extract_expression(text::String)
    # Use Symbolics to create the expression
    using_symbolics = try
        @eval using Symbolics
        true
    catch
        false
    end

    if !using_symbolics
        return text  # Return as string if Symbolics not available
    end

    # Try to find expression patterns
    # Look for polynomial-like patterns

    # Normalize superscripts: ³ → ^3, ² → ^2
    normalized = replace(text, "³" => "^3", "²" => "^2", "¹" => "^1")

    # Try to extract expression between quotes or after certain keywords
    patterns = [
        r"derivative of\s+(.+?)(?:\?|$)"i,
        r"differentiate\s+(.+?)(?:\?|$)"i,
        r"integral of\s+(.+?)(?:\?|$)"i,
        r"integrate\s+(.+?)(?:\?|$)"i,
        r"simplify\s+(.+?)(?:\?|$)"i,
        r"expression\s+(.+?)(?:\?|$)"i,
    ]

    for pattern in patterns
        m = match(pattern, normalized)
        if m !== nothing
            expr_str = strip(m.captures[1])
            return parse_math_expression(expr_str)
        end
    end

    # Fallback: try to parse the whole text after normalization
    return parse_math_expression(normalized)
end

"""
Clean and normalize a math expression string for tool consumption.
Returns a string in Julia-compatible format that tools can parse.
"""
function parse_math_expression(expr_str::String)
    # Clean up the expression
    clean = strip(expr_str)

    # Remove spaces around operators but keep structure
    clean = replace(clean, r"\s*\+\s*" => " + ")
    clean = replace(clean, r"\s*-\s*" => " - ")
    clean = replace(clean, r"\s*\*\s*" => "*")

    # Convert to Julia syntax: 2x → 2*x
    clean = replace(clean, r"(\d)([a-z])" => s"\1*\2")

    # Normalize power notation
    clean = replace(clean, "^" => "^")

    return clean
end

function execute_goal(
    state::PipelineState,
    goal::GoalNode,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)::Union{Any, Nothing}

    bus = config.event_bus

    # Check fallback mode
    fallback_mode = should_use_fallback(
        EXECUTOR,
        circuit_open=!can_execute(config.circuit_breakers, EXECUTOR),
        budget_exceeded=!can_spend(config.token_budget, EXECUTOR, 500),
        llm_available=llm_available
    )

    # Direct tool execution (fallback or when we have a clear tool hint)
    if fallback_mode == FALLBACK_FULL || !llm_available
        emit_agent_thinking!(bus, EXECUTOR, "Using direct tool execution...")

        if goal.tool_hint !== nothing
            # Resolve strategy name to actual tool name
            resolved_tool = resolve_tool_name(goal.tool_hint)
            return execute_tool_directly(resolved_tool, goal, state, bus)
        else
            # Try to infer tool from goal description
            tool_name = infer_tool_from_goal(goal)
            if tool_name !== nothing
                return execute_tool_directly(tool_name, goal, state, bus)
            end

            # Fallback to placeholder if no tool can be determined
            return Dict{Symbol, Any}(
                :computed => false,
                :error => "No tool found for goal",
                :goal => goal.description
            )
        end
    end

    # Use LLM to prepare tool call (when available and budget permits)
    system_prompt = load_system_prompt(EXECUTOR)

    goal_dict = Dict{Symbol, Any}(
        :id => string(goal.id),
        :description => goal.description,
        :type => string(goal.type),
        :tool_hint => goal.tool_hint !== nothing ? string(goal.tool_hint) : "auto"
    )

    tool_def = Dict{Symbol, Any}(:name => goal.tool_hint)
    memory = Dict{Symbol, Any}(Symbol(string(k)) => v for (k, v) in state.working_memory)
    knowledge = Dict{Symbol, Any}()

    user_content = build_executor_prompt(goal_dict, tool_def, memory, knowledge)
    messages = build_messages(system_prompt, user_content)

    response = chat(llm_config, messages)

    if !response.success
        record_failure!(config.circuit_breakers, EXECUTOR)
        # Fall back to direct execution
        if goal.tool_hint !== nothing
            resolved_tool = resolve_tool_name(goal.tool_hint)
            return execute_tool_directly(resolved_tool, goal, state, bus)
        end
        return nothing
    end

    try
        tool_call = parse_tool_call(response.content)
        record_success!(config.circuit_breakers, EXECUTOR)
        spend!(config.token_budget, EXECUTOR,
            response.prompt_tokens + response.completion_tokens)
        state.total_llm_calls += 1
        state.total_tokens_used += response.prompt_tokens + response.completion_tokens

        # Actually invoke the tool (resolve strategy name if needed)
        tool_name = resolve_tool_name(tool_call.tool)
        tool = get_tool(TOOL_REGISTRY, tool_name)

        if tool !== nothing
            # Merge LLM-provided parameters with extracted ones
            inputs = extract_tool_inputs(tool, goal, state)
            for (k, v) in tool_call.parameters
                inputs[k] = v
            end

            emit_agent_thinking!(bus, EXECUTOR, "Executing $(tool_name)...")

            try
                result_value = tool.implementation(inputs)
                return Dict{Symbol, Any}(
                    :tool => tool_name,
                    :parameters => inputs,
                    :reasoning => tool_call.reasoning,
                    :result => result_value,
                    :computed => true
                )
            catch tool_error
                return Dict{Symbol, Any}(
                    :tool => tool_name,
                    :parameters => inputs,
                    :reasoning => tool_call.reasoning,
                    :error => string(tool_error),
                    :computed => false
                )
            end
        else
            # Tool not found, return what LLM provided
            return Dict{Symbol, Any}(
                :tool => tool_name,
                :parameters => tool_call.parameters,
                :reasoning => tool_call.reasoning,
                :computed => true,
                :warning => "Tool not in registry"
            )
        end

    catch e
        record_failure!(config.circuit_breakers, EXECUTOR)
        # Fall back to direct execution on parse error
        if goal.tool_hint !== nothing
            resolved_tool = resolve_tool_name(goal.tool_hint)
            return execute_tool_directly(resolved_tool, goal, state, bus)
        end
        return nothing
    end
end

"""Map strategy/hint names to actual tool names."""
const TOOL_NAME_MAP = Dict{Symbol, Symbol}(
    :symbolic_derivation => :differentiate,
    :symbolic_integration => :integrate,
    :symbolic_simplify => :simplify,
    :symbolic_solve => :solve_equation,
    :eigenvalue_stability => :eigenvalues,
    :matrix_eigenvalues => :eigenvalues,
    :compute_jacobian => :jacobian,
    :compute_stability => :stability_analysis,
    :check_stability => :stability_analysis,
    :lyapunov_stability => :stability_analysis,
    :hohmann_transfer => :hohmann_transfer,
    :lambert_arc => :lambert_solver,
    :get_body_ephemeris => :get_ephemeris,
    :ephemeris_lookup => :get_ephemeris,
    :orbital_velocity => :orbital_velocity,
    :compute_orbital_velocity => :orbital_velocity,
)

"""Resolve tool name from hint, mapping strategy names to tool names."""
function resolve_tool_name(hint::Symbol)::Symbol
    get(TOOL_NAME_MAP, hint, hint)
end

"""Infer tool from goal description when no hint is provided."""
function infer_tool_from_goal(goal::GoalNode)::Union{Symbol, Nothing}
    desc = lowercase(goal.description)

    if occursin("derivative", desc) || occursin("differentiate", desc)
        return :differentiate
    elseif occursin("integral", desc) || occursin("integrate", desc)
        return :integrate
    elseif occursin("simplify", desc)
        return :simplify
    elseif occursin("solve", desc)
        return :solve_equation
    elseif occursin("stability", desc) || occursin("stable", desc) || occursin("fixed point", desc)
        return :stability_analysis
    elseif occursin("eigenvalue", desc)
        return :eigenvalues
    elseif occursin("jacobian", desc)
        return :jacobian
    elseif occursin("hohmann", desc) || occursin("transfer", desc)
        return :hohmann_transfer
    elseif occursin("ephemeris", desc)
        return :get_ephemeris
    end

    return nothing
end

"""Verify a goal result."""
function verify_result(
    state::PipelineState,
    goal::GoalNode,
    result::Any,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)::VerificationVerdict

    bus = config.event_bus

    fallback_mode = should_use_fallback(
        VERIFIER,
        circuit_open=!can_execute(config.circuit_breakers, VERIFIER),
        budget_exceeded=!can_spend(config.token_budget, VERIFIER, 500),
        llm_available=llm_available
    )

    if fallback_mode == FALLBACK_FULL
        return fallback_verify(result, Dict{Symbol, Any}())
    end

    system_prompt = load_system_prompt(VERIFIER)

    goal_dict = Dict{Symbol, Any}(
        :id => string(goal.id),
        :description => goal.description,
        :verification => goal.verification_type
    )

    result_dict = if result isa Dict
        result
    else
        Dict{Symbol, Any}(:value => result)
    end

    expected = Dict{Symbol, Any}()  # Would be populated with bounds/references
    physical_laws = String[]  # Would be populated based on domain

    user_content = build_verifier_prompt(goal_dict, result_dict, expected, physical_laws)
    messages = build_messages(system_prompt, user_content)

    response = chat(llm_config, messages)

    if !response.success
        record_failure!(config.circuit_breakers, VERIFIER)
        return fallback_verify(result, Dict{Symbol, Any}())
    end

    try
        verdict = parse_verdict(response.content)
        record_success!(config.circuit_breakers, VERIFIER)
        spend!(config.token_budget, VERIFIER,
            response.prompt_tokens + response.completion_tokens)
        state.total_llm_calls += 1
        state.total_tokens_used += response.prompt_tokens + response.completion_tokens

        return verdict

    catch e
        record_failure!(config.circuit_breakers, VERIFIER)
        return fallback_verify(result, Dict{Symbol, Any}())
    end
end

"""Run the explainer agent."""
function run_explainer(
    state::PipelineState,
    config::SupervisorConfig,
    llm_config::LLMConfig,
    llm_available::Bool
)::GeneratedExplanation

    bus = config.event_bus
    emit_agent_start!(bus, EXPLAINER, "Generating explanation", progress=0.9)

    fallback_mode = should_use_fallback(
        EXPLAINER,
        circuit_open=!can_execute(config.circuit_breakers, EXPLAINER),
        budget_exceeded=!can_spend(config.token_budget, EXPLAINER, 1000),
        llm_available=llm_available
    )

    if fallback_mode == FALLBACK_FULL
        emit_agent_thinking!(bus, EXPLAINER, "Using template-based fallback")
        final_result = isempty(state.working_memory) ? nothing :
            last(collect(values(state.working_memory)))
        explanation = fallback_explain(state.query, state.execution_trace, final_result)
        emit_agent_complete!(bus, EXPLAINER, "Explanation generated (fallback)", progress=0.95)
        return explanation
    end

    system_prompt = load_system_prompt(EXPLAINER)

    intent_dict = Dict{Symbol, Any}(
        :intent_type => string(state.intent.intent_type),
        :confidence => state.intent.confidence
    )

    final_result = isempty(state.working_memory) ?
        Dict{Symbol, Any}() :
        last(collect(values(state.working_memory)))

    verification_summary = Dict{Symbol, Any}(
        :total_checks => length(state.verification_results),
        :passed => count(v -> v.status == :PASS, values(state.verification_results)),
        :overall_confidence => isempty(state.verification_results) ? 0.5 :
            mean([v.confidence for v in values(state.verification_results)])
    )

    user_content = build_explainer_prompt(
        state.query,
        intent_dict,
        state.execution_trace,
        final_result isa Dict ? final_result : Dict{Symbol, Any}(:result => final_result),
        verification_summary
    )
    messages = build_messages(system_prompt, user_content)

    emit_agent_thinking!(bus, EXPLAINER, "Generating explanation...")

    response = if config.enable_streaming
        chat_with_events(llm_config, messages, bus, EXPLAINER)
    else
        chat(llm_config, messages)
    end

    if !response.success
        record_failure!(config.circuit_breakers, EXPLAINER)
        emit_agent_failed!(bus, EXPLAINER, response.error)
        return fallback_explain(state.query, state.execution_trace, final_result)
    end

    try
        explanation = parse_explanation(response.content)
        record_success!(config.circuit_breakers, EXPLAINER)
        spend!(config.token_budget, EXPLAINER,
            response.prompt_tokens + response.completion_tokens)
        state.total_llm_calls += 1
        state.total_tokens_used += response.prompt_tokens + response.completion_tokens

        emit_agent_complete!(bus, EXPLAINER, "Explanation generated", progress=0.95)
        return explanation

    catch e
        record_failure!(config.circuit_breakers, EXPLAINER)
        emit_agent_failed!(bus, EXPLAINER, "Parse error: $(e)")
        return fallback_explain(state.query, state.execution_trace, final_result)
    end
end

#=============================================================================
  Response Builders
=============================================================================#

"""Build final AgentResponse from pipeline state."""
function build_response(state::PipelineState)::AgentResponse
    # Get final result
    result = if !isempty(state.working_memory)
        last(collect(values(state.working_memory)))
    else
        nothing
    end

    # Build explanation
    explanation = if state.explanation !== nothing
        Explanation(
            state.explanation.summary,
            [], # Would convert to Step[]
            Dict{String, Any}(),
            state.explanation.assumptions,
            String[],
            String[],
            String[]
        )
    else
        Explanation("Computation completed")
    end

    # Calculate confidence
    confidence = if !isempty(state.verification_results)
        mean([v.confidence for v in values(state.verification_results)])
    else
        state.intent !== nothing ? state.intent.confidence : 0.5
    end

    execution_time = (now() - state.start_time).value

    AgentResponse(
        result,
        explanation,
        confidence,
        [],  # tool_invocations - would be populated
        [],  # verification_results - would convert from state
        execution_time,
        state.session_id
    )
end

"""Build clarification response."""
function build_clarification_response(state::PipelineState)::AgentResponse
    explanation = Explanation(
        "Clarification needed: $(state.intent.clarification_needed)"
    )

    AgentResponse(
        Dict(:clarification_needed => state.intent.clarification_needed),
        explanation,
        0.0,
        [],
        [],
        0,
        state.session_id
    )
end

"""Build error response."""
function build_error_response(state::PipelineState, error::Exception)::AgentResponse
    explanation = Explanation(
        "Error: $(error)"
    )

    execution_time = (now() - state.start_time).value

    AgentResponse(
        Dict(:error => string(error)),
        explanation,
        0.0,
        [],
        [],
        execution_time,
        state.session_id
    )
end

#=============================================================================
  Utility Functions
=============================================================================#

"""Calculate mean of a collection."""
function mean(xs)
    isempty(xs) ? 0.0 : sum(xs) / length(xs)
end

"""Summarize a result for display."""
function summarize_result(result::Any)::String
    if result === nothing
        return "null"
    elseif result isa Number
        return string(round(result, sigdigits=4))
    elseif result isa Dict
        return "{$(length(result)) fields}"
    elseif result isa Vector
        return "[$(length(result)) items]"
    else
        s = string(result)
        return length(s) > 50 ? s[1:50] * "..." : s
    end
end

end # module Supervisor
