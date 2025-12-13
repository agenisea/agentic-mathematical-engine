module AgenticMathematicalEngine

#=
    Amy - AgenticMathematicalEngine

An agentic mathematical reasoning engine for scientific and engineering computation.
Enables natural language interaction to solve complex mathematical problems
through autonomous planning, execution, verification, and explanation.

Features:
- Seven mathematical domains: Symbolic, Numerical, Tensor, Coordinate, Propulsion, Matrix, Physics
- Dynamic problem decomposition and planning
- Automatic tool selection and execution
- Built-in verification and confidence estimation
- Natural language explanation generation
- LLM-powered understanding and reasoning (via Ollama/DeepSeek-R1)
- Real-time event streaming for pipeline observability

Usage:
    using AgenticMathematicalEngine

    # Rule-based mode (original)
    response = solve("Design a Hohmann transfer from Earth to Mars")

    # LLM-powered mode with real-time events
    response, events = solve_llm("Design a Hohmann transfer from Earth to Mars")
=#

using UUIDs
using Dates
using LinearAlgebra

# Core types
include("types/goals.jl")
include("types/plans.jl")
include("types/memory.jl")
include("types/tools.jl")
include("types/results.jl")

# LLM types (events, agents, structured outputs)
include("types/llm.jl")

# Utilities
include("util/units.jl")
include("util/logging.jl")
include("util/latex.jl")

# Knowledge base
include("knowledge/constants.jl")
include("knowledge/bodies.jl")
include("knowledge/materials.jl")
include("knowledge/references.jl")

# Tool suite
include("tools/registry.jl")
include("tools/symbolic.jl")
include("tools/numerical.jl")
include("tools/tensor.jl")
include("tools/coordinate.jl")
include("tools/propulsion.jl")
include("tools/matrix.jl")
include("tools/physics.jl")
include("tools/verification.jl")

# Agent components
include("agent/core.jl")
include("agent/understanding.jl")
include("agent/planning.jl")
include("agent/execution.jl")
include("agent/verification.jl")
include("agent/explanation.jl")

# Strategies
include("strategies/base.jl")
include("strategies/trajectory.jl")
include("strategies/stability.jl")
include("strategies/derivation.jl")
include("strategies/simulation.jl")
include("strategies/optimization.jl")

# LLM Integration Layer
include("llm/events.jl")
include("llm/client.jl")
include("llm/parser.jl")
include("llm/prompts.jl")
include("llm/fallback.jl")

# Orchestration Layer
include("orchestration/resilience.jl")
include("orchestration/budget.jl")
include("orchestration/parallel.jl")
include("orchestration/supervisor.jl")

# Exports - Core
export solve, Agent, AgentConfig, AgentResponse
export Goal, Plan, WorkingMemory
export ToolDefinition, ToolInvocation
export IntentType, GoalType, GoalStatus, PlanStatus

# Exports - Tool Registry
export TOOL_REGISTRY, get_tool, select_tools_for_goal

# Exports - LLM Integration
export solve_llm, LLMAgent, with_events, check_llm_status
export PipelineConfig, default_pipeline_config
export EventType, AgentRole, PipelineEvent
export PIPELINE_START, PIPELINE_COMPLETE, PIPELINE_FAILED
export AGENT_START, AGENT_THINKING, AGENT_COMPLETE, AGENT_FAILED, AGENT_FALLBACK
export GOAL_START, GOAL_PROGRESS, GOAL_COMPLETE, GOAL_FAILED
export TOOL_INVOKE, TOOL_RESULT
export VERIFY_START, VERIFY_PASS, VERIFY_FAIL, VERIFY_WARN
export PLAN_GENERATED, REPLAN_TRIGGERED
export LLM_REQUEST, LLM_RESPONSE, LLM_TOKEN
export BUDGET_WARNING, BUDGET_EXCEEDED, CIRCUIT_OPEN, CIRCUIT_CLOSE, TIMEOUT_WARNING
export EventChannel, subscribe, emit!, close_event_bus!, dropped_count
export emit_pipeline_start!, emit_pipeline_complete!, emit_pipeline_failed!
export emit_agent_start!, emit_agent_thinking!, emit_agent_complete!, emit_agent_failed!
export emit_goal_start!, emit_goal_progress!, emit_goal_complete!, emit_goal_failed!
export emit_verify!, emit_plan_generated!, emit_replan!, emit_llm_token!
export LLMConfig, LLMRequest, LLMResponse, ChatMessage, MessageRole
export SYSTEM_ROLE, USER_ROLE, ASSISTANT_ROLE
export StructuredIntent, PlannedGoals, GoalNode, VerificationVerdict
export ToolCallSpec, GeneratedExplanation, FailureRecord
export PipelineStatus, PIPELINE_INIT, PIPELINE_INTERPRETING, PIPELINE_PLANNING
export PIPELINE_EXECUTING, PIPELINE_VERIFYING, PIPELINE_EXPLAINING
export PIPELINE_DONE, PIPELINE_ERROR, PIPELINE_CLARIFYING
export INTERPRETER, PLANNER, EXECUTOR, VERIFIER, EXPLAINER, SUPERVISOR

"""
    solve(query::String; config::AgentConfig=default_config()) -> AgentResponse

Main entry point for the agentic mathematical engine.

# Arguments
- `query`: Natural language description of the problem to solve
- `config`: Optional configuration for the agent

# Returns
- `AgentResponse` containing the result, explanation, and confidence

# Example
```julia
response = solve("What is the derivative of x³ + 2x²?")
println(response.result)  # 3x² + 4x
```
"""
function solve(query::String; config::AgentConfig=default_config())
    ctx = AgentContext(
        session_id = uuid4(),
        query = query,
        goal_stack = Goal[],
        current_plan = Plan(),
        memory = WorkingMemory(),
        tool_invocations = ToolInvocation[],
        verification_results = VerificationResult[],
        confidence = 1.0,
        history = Turn[],
        config = config,
    )

    response = agent_loop(query, ctx)
    return response
end

"""
    Agent()

Create a stateful agent for multi-turn conversations.

# Example
```julia
agent = Agent()
response1 = agent("Set up a simple harmonic oscillator")
response2 = agent("Now add damping")  # Uses previous context
```
"""
mutable struct Agent
    context::Union{AgentContext, Nothing}
    config::AgentConfig

    Agent(; config::AgentConfig=default_config()) = new(nothing, config)
end

function (agent::Agent)(query::String)
    if agent.context === nothing
        agent.context = AgentContext(
            session_id = uuid4(),
            query = query,
            goal_stack = Goal[],
            current_plan = Plan(),
            memory = WorkingMemory(),
            tool_invocations = ToolInvocation[],
            verification_results = VerificationResult[],
            confidence = 1.0,
            history = Turn[],
            config = agent.config,
        )
    else
        agent.context.query = query
        push!(agent.context.history, Turn(query, nothing))
    end

    response = agent_loop(query, agent.context)
    push!(agent.context.history, Turn(query, response))
    return response
end

#=============================================================================
  LLM-Powered Interface
=============================================================================#

"LLM-powered entry point. Returns (AgentResponse, EventChannel) for result and real-time events."
function solve_llm(query::String; config::PipelineConfig=default_pipeline_config())
    supervisor_config = Supervisor.SupervisorConfig(pipeline_config=config)
    return Supervisor.run_pipeline(query, config=supervisor_config)
end

"""
    LLMAgent

Create a stateful LLM-powered agent for multi-turn conversations.

# Example
```julia
agent = LLMAgent()
response1, events1 = agent("Set up a simple harmonic oscillator")
response2, events2 = agent("Now add damping")  # Uses previous context
```
"""
mutable struct LLMAgent
    config::PipelineConfig
    history::Vector{Tuple{String, AgentResponse}}

    LLMAgent(; config::PipelineConfig=default_pipeline_config()) =
        new(config, Tuple{String, AgentResponse}[])
end

function (agent::LLMAgent)(query::String)
    # Build context from history
    # TODO: Pass conversation history to interpreter

    response, events = solve_llm(query, config=agent.config)
    push!(agent.history, (query, response))

    return (response, events)
end

"""Reset LLM agent history."""
function reset!(agent::LLMAgent)
    empty!(agent.history)
end

#=============================================================================
  Convenience Functions
=============================================================================#

"""
    with_events(f::Function, query::String; config=default_pipeline_config())

Run LLM solve with an event handler function.

# Example
```julia
with_events("Compute orbital velocity at 400km altitude") do event
    if event.type == AGENT_THINKING
        println("💭 ", event.message)
    elseif event.type == GOAL_COMPLETE
        println("✓ ", event.message)
    end
end
```
"""
function with_events(f::Function, query::String; config::PipelineConfig=default_pipeline_config())
    supervisor_config = Supervisor.SupervisorConfig(pipeline_config=config)
    sub = subscribe(supervisor_config.event_bus)

    # Start event consumer
    consumer_task = @async begin
        for event in sub
            try
                f(event)
            catch e
                @error "Event handler error" exception=e
            end
            event.type == PIPELINE_COMPLETE && break
            event.type == PIPELINE_FAILED && break
        end
    end

    # Run pipeline
    response, _ = Supervisor.run_pipeline(query, config=supervisor_config)

    # Wait for consumer to finish
    wait(consumer_task)

    return response
end

"""
Check if Ollama is available and the configured model is ready.
"""
function check_llm_status(; config::PipelineConfig=default_pipeline_config())
    llm_config = LLMConfig(
        base_url=config.ollama_base_url,
        model=config.default_model
    )

    available = OllamaClient.is_available(llm_config)

    if available
        models = OllamaClient.list_models(llm_config)
        has_model = config.default_model in models

        return Dict(
            :available => true,
            :model => config.default_model,
            :model_ready => has_model,
            :all_models => models
        )
    else
        return Dict(
            :available => false,
            :model => config.default_model,
            :model_ready => false,
            :error => "Cannot connect to Ollama at $(config.ollama_base_url)"
        )
    end
end

end # module
