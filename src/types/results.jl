"""
Result type definitions for the agent.
"""

"""
    VerificationResult

Result of verifying a computation.
"""
struct VerificationResult
    passed::Bool
    method::Symbol
    details::String
    deviation::Union{Float64, Nothing}
    timestamp::DateTime
end

VerificationResult(passed::Bool, method::Symbol, details::String) =
    VerificationResult(passed, method, details, nothing, now())

VerificationResult(passed::Bool, method::Symbol, details::String, deviation::Float64) =
    VerificationResult(passed, method, details, deviation, now())

"""
    Step

A single step in the reasoning trace.
"""
struct Step
    number::Int
    description::String
    tool_used::Union{Symbol, Nothing}
    input_summary::String
    output_summary::String
    reasoning::String
    confidence::Float64
    duration_ms::Int
end

"""
    Explanation

Complete explanation of the agent's reasoning.
"""
struct Explanation
    summary::String
    reasoning_steps::Vector{Step}
    key_results::Dict{String, Any}
    assumptions::Vector{String}
    confidence_factors::Vector{String}
    alternative_approaches::Vector{String}
    references::Vector{String}
end

Explanation(summary::String) = Explanation(
    summary, Step[], Dict{String, Any}(), String[], String[], String[], String[]
)

"""
    AgentResponse

The complete response from the agent.
"""
struct AgentResponse
    result::Any
    explanation::Explanation
    confidence::Float64
    tool_invocations::Vector{ToolInvocation}
    verification_results::Vector{VerificationResult}
    execution_time_ms::Int
    session_id::UUID
end

"""Get a human-readable summary of the response."""
function summary(response::AgentResponse)::String
    response.explanation.summary
end

"""Get the reasoning trace as a string."""
function reasoning_trace(response::AgentResponse)::String
    lines = String[]
    push!(lines, "## Reasoning Trace\n")

    for step in response.explanation.reasoning_steps
        push!(lines, "### Step $(step.number): $(step.description)")
        push!(lines, step.reasoning)
        if step.tool_used !== nothing
            push!(lines, "Used tool: `$(step.tool_used)`")
        end
        push!(lines, "Result: $(step.output_summary)\n")
    end

    join(lines, "\n")
end

"""
    Turn

A single turn in a multi-turn conversation.
"""
struct Turn
    query::String
    response::Union{AgentResponse, Nothing}
    timestamp::DateTime
end

Turn(query::String, response::Union{AgentResponse, Nothing}) =
    Turn(query, response, now())

"""
    AgentConfig

Configuration for the agent.
"""
struct AgentConfig
    max_tool_calls::Int
    max_plan_revisions::Int
    verification_level::Symbol      # :minimal, :standard, :thorough
    explanation_detail::Symbol      # :brief, :standard, :verbose
    timeout_seconds::Int
    enable_backtracking::Bool
end

"""Default agent configuration."""
function default_config()::AgentConfig
    AgentConfig(
        50,          # max_tool_calls
        5,           # max_plan_revisions
        :standard,   # verification_level
        :standard,   # explanation_detail
        300,         # timeout_seconds
        true         # enable_backtracking
    )
end

"""
    AgentContext

Complete context for agent execution.
"""
mutable struct AgentContext
    session_id::UUID
    query::String
    goal_stack::Vector{Goal}
    current_plan::Plan
    memory::WorkingMemory
    tool_invocations::Vector{ToolInvocation}
    verification_results::Vector{VerificationResult}
    confidence::Float64
    history::Vector{Turn}
    config::AgentConfig
    start_time::DateTime

    function AgentContext(;
            session_id::UUID,
            query::String,
            goal_stack::Vector{Goal},
            current_plan::Plan,
            memory::WorkingMemory,
            tool_invocations::Vector{ToolInvocation},
            verification_results::Vector{VerificationResult},
            confidence::Float64,
            history::Vector{Turn},
            config::AgentConfig)
        new(session_id, query, goal_stack, current_plan, memory,
            tool_invocations, verification_results, confidence,
            history, config, now())
    end
end

"""Update confidence based on verification result."""
function update_confidence!(ctx::AgentContext, result::VerificationResult)
    if result.passed
        # Slight boost for passing verification
        ctx.confidence = min(1.0, ctx.confidence * 1.02)
    else
        # Reduce confidence on failure
        ctx.confidence *= 0.9
    end
end

"""Record a tool invocation."""
function record_invocation!(ctx::AgentContext, inv::ToolInvocation)
    push!(ctx.tool_invocations, inv)
end

"""Record a verification result."""
function record_verification!(ctx::AgentContext, result::VerificationResult)
    push!(ctx.verification_results, result)
    update_confidence!(ctx, result)
end

"""Check if we've exceeded the tool call limit."""
function tool_limit_exceeded(ctx::AgentContext)::Bool
    length(ctx.tool_invocations) >= ctx.config.max_tool_calls
end

"""Check if we've exceeded the timeout."""
function timeout_exceeded(ctx::AgentContext)::Bool
    elapsed = (now() - ctx.start_time).value / 1000  # Convert to seconds
    elapsed >= ctx.config.timeout_seconds
end
