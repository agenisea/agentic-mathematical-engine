"""
LLM integration types for the agentic engine.
Defines event types, agent types, and LLM request/response structures.
"""

using UUIDs
using Dates

#=============================================================================
  Event Types for Real-Time Feedback
=============================================================================#

"""
Types of events emitted during pipeline execution.
"""
@enum EventType begin
    # Pipeline lifecycle
    PIPELINE_START
    PIPELINE_COMPLETE
    PIPELINE_FAILED

    # Agent lifecycle
    AGENT_START
    AGENT_THINKING
    AGENT_COMPLETE
    AGENT_FAILED
    AGENT_FALLBACK

    # Goal execution
    GOAL_START
    GOAL_PROGRESS
    GOAL_COMPLETE
    GOAL_FAILED

    # Tool invocation
    TOOL_INVOKE
    TOOL_RESULT

    # Verification
    VERIFY_START
    VERIFY_PASS
    VERIFY_FAIL
    VERIFY_WARN

    # Planning
    PLAN_GENERATED
    REPLAN_TRIGGERED

    # LLM interaction
    LLM_REQUEST
    LLM_RESPONSE
    LLM_TOKEN

    # Budget/resilience
    BUDGET_WARNING
    BUDGET_EXCEEDED
    CIRCUIT_OPEN
    CIRCUIT_CLOSE
    TIMEOUT_WARNING
end

"""
Types of agents in the multi-agent system.
"""
@enum AgentRole begin
    INTERPRETER   # Natural language understanding
    PLANNER       # Problem decomposition
    EXECUTOR      # Tool invocation
    VERIFIER      # Result validation
    EXPLAINER     # Explanation generation
    SUPERVISOR    # Orchestration
end

"""
    PipelineEvent

A single event emitted during pipeline execution for real-time feedback.
"""
struct PipelineEvent
    id::UUID
    timestamp::DateTime
    type::EventType
    agent::Union{AgentRole, Nothing}
    goal_id::Union{UUID, Nothing}
    data::Dict{Symbol, Any}
    progress::Union{Float64, Nothing}  # 0.0 - 1.0
    message::String
end

function PipelineEvent(
    type::EventType;
    agent::Union{AgentRole, Nothing}=nothing,
    goal_id::Union{UUID, Nothing}=nothing,
    data::Dict{Symbol, Any}=Dict{Symbol, Any}(),
    progress::Union{Float64, Nothing}=nothing,
    message::String=""
)
    PipelineEvent(uuid4(), now(), type, agent, goal_id, data, progress, message)
end

#=============================================================================
  LLM Request/Response Types
=============================================================================#

"""
Role of a message in LLM conversation.
"""
@enum MessageRole begin
    SYSTEM_ROLE
    USER_ROLE
    ASSISTANT_ROLE
end

"""
    ChatMessage

A single message in an LLM conversation.
"""
struct ChatMessage
    role::MessageRole
    content::String
end

ChatMessage(role::Symbol, content::String) = ChatMessage(
    role == :system ? SYSTEM_ROLE :
    role == :user ? USER_ROLE :
    ASSISTANT_ROLE,
    content
)

"""
    LLMConfig

Configuration for LLM connection.
"""
struct LLMConfig
    base_url::String
    model::String
    temperature::Float64
    max_tokens::Int
    timeout_ms::Int

    function LLMConfig(;
        base_url::String="http://localhost:11434",
        model::String="deepseek-r1:latest",
        temperature::Float64=0.1,
        max_tokens::Int=4096,
        timeout_ms::Int=360000
    )
        new(base_url, model, temperature, max_tokens, timeout_ms)
    end
end

"""
    LLMRequest

A request to the LLM.
"""
struct LLMRequest
    model::String
    messages::Vector{ChatMessage}
    temperature::Float64
    max_tokens::Int
    stream::Bool
end

function LLMRequest(config::LLMConfig, messages::Vector{ChatMessage}; stream::Bool=false)
    LLMRequest(config.model, messages, config.temperature, config.max_tokens, stream)
end

"""
    LLMResponse

Response from the LLM.
"""
struct LLMResponse
    content::String
    model::String
    done::Bool
    total_duration_ns::Int64
    prompt_tokens::Int
    completion_tokens::Int
    success::Bool
    error::Union{String, Nothing}
end

LLMResponse(content::String, model::String, prompt_tokens::Int, completion_tokens::Int) =
    LLMResponse(content, model, true, 0, prompt_tokens, completion_tokens, true, nothing)

LLMResponse(error::String) =
    LLMResponse("", "", true, 0, 0, 0, false, error)

#=============================================================================
  Agent Configuration
=============================================================================#

"""
    LLMAgentConfig

Configuration for a single LLM agent.
"""
struct LLMAgentConfig
    role::AgentRole
    model::String
    system_prompt::String
    temperature::Float64
    max_input_tokens::Int
    max_output_tokens::Int
    timeout_ms::Int
end

"""
    PipelineConfig

Configuration for the entire LLM pipeline.
"""
mutable struct PipelineConfig
    # LLM settings
    ollama_base_url::String
    default_model::String

    # Agent-specific configs
    interpreter_config::LLMAgentConfig
    planner_config::LLMAgentConfig
    executor_config::LLMAgentConfig
    verifier_config::LLMAgentConfig
    explainer_config::LLMAgentConfig

    # Event settings
    emit_llm_tokens::Bool
    emit_reasoning::Bool
    emit_intermediate_results::Bool

    # Budget settings
    total_token_budget::Int
    soft_limit_ratio::Float64

    # Resilience settings
    max_retries::Int
    max_replans::Int
    enable_fallback::Bool

    # Timeout settings
    global_timeout_ms::Int

    # Parallel execution settings
    enable_parallel_execution::Bool     # Enable parallel goal execution
    max_concurrent_goals::Int           # Max goals to run in parallel
    enable_parallel_verification::Bool  # Verify concurrently with next goal
    parallel_batch_size::Int            # Max goals per scheduling batch
end

"""Default pipeline configuration using DeepSeek-R1."""
function default_pipeline_config()
    model = "deepseek-r1:latest"

    PipelineConfig(
        # Ollama
        "http://localhost:11434",
        model,

        # Interpreter - intent detection
        LLMAgentConfig(INTERPRETER, model, "", 0.1, 2048, 1024, 30000),

        # Planner - reasoning and decomposition
        LLMAgentConfig(PLANNER, model, "", 0.2, 4096, 2048, 60000),

        # Executor - tool mapping
        LLMAgentConfig(EXECUTOR, model, "", 0.0, 2048, 512, 30000),

        # Verifier - validation
        LLMAgentConfig(VERIFIER, model, "", 0.0, 1024, 512, 30000),

        # Explainer - prose generation
        LLMAgentConfig(EXPLAINER, model, "", 0.3, 4096, 2048, 60000),

        # Events - full observability
        true,   # emit_llm_tokens
        true,   # emit_reasoning
        true,   # emit_intermediate_results

        # Budget - generous for DeepSeek-R1's lengthy <think> reasoning
        131072, # total_token_budget
        0.85,   # soft_limit_ratio

        # Resilience
        3,      # max_retries
        3,      # max_replans
        true,   # enable_fallback

        # Timeout
        180000, # global_timeout_ms (3 minutes for reasoning model)

        # Parallel execution - enabled by default for performance
        true,   # enable_parallel_execution
        4,      # max_concurrent_goals
        true,   # enable_parallel_verification
        8       # parallel_batch_size
    )
end

#=============================================================================
  Pipeline State
=============================================================================#

"""
Status of the pipeline.
"""
@enum PipelineStatus begin
    PIPELINE_INIT
    PIPELINE_INTERPRETING
    PIPELINE_CLARIFYING
    PIPELINE_PLANNING
    PIPELINE_EXECUTING
    PIPELINE_VERIFYING
    PIPELINE_EXPLAINING
    PIPELINE_DONE
    PIPELINE_ERROR
end

"""
    StructuredIntent

Structured intent parsed by the Interpreter agent.
"""
struct StructuredIntent
    intent_type::IntentType
    confidence::Float64
    entities::Dict{Symbol, Any}
    constraints::Dict{Symbol, Any}
    clarification_needed::Union{String, Nothing}
end

"""
    GoalNode

A goal in the planned goal DAG.
"""
struct GoalNode
    id::UUID
    description::String
    type::GoalType
    tool_hint::Union{Symbol, Nothing}
    dependencies::Vector{UUID}
    expected_outputs::Vector{Symbol}
    verification_type::Union{Symbol, Nothing}
end

function GoalNode(
    description::String;
    type::GoalType=COMPUTE,
    tool_hint::Union{Symbol, Nothing}=nothing,
    dependencies::Vector{UUID}=UUID[],
    expected_outputs::Vector{Symbol}=Symbol[],
    verification_type::Union{Symbol, Nothing}=nothing
)
    GoalNode(uuid4(), description, type, tool_hint, dependencies, expected_outputs, verification_type)
end

"""
    PlannedGoals

Complete plan generated by the Planner agent.
"""
struct PlannedGoals
    strategy::Symbol
    goals::Vector{GoalNode}
    execution_order::Vector{UUID}
    estimated_complexity::Symbol
    alternative_strategies::Vector{Symbol}
end

"""
    VerificationVerdict

Verdict from the Verifier agent.
"""
struct VerificationVerdict
    status::Symbol  # :PASS, :FAIL, :WARN
    confidence::Float64
    checks::Vector{Dict{Symbol, Any}}
    issues::Vector{String}
    recommendation::Symbol  # :PROCEED, :RETRY, :REPLAN, :ABORT
end

"""
    ToolCallSpec

Specification for a tool call from the Executor agent.
"""
struct ToolCallSpec
    tool::Symbol
    parameters::Dict{Symbol, Any}
    precondition_results::Dict{String, Bool}
    reasoning::String
end

"""
    GeneratedExplanation

Explanation from the Explainer agent.
"""
struct GeneratedExplanation
    summary::String
    explanation::String
    equations::Vector{String}
    key_results::Vector{Dict{Symbol, Any}}
    assumptions::Vector{String}
    limitations::Vector{String}
    confidence_note::String
end

#=============================================================================
  Failure Tracking
=============================================================================#

"""
    FailureRecord

Record of a failure for replanning.
"""
struct FailureRecord
    goal_id::UUID
    agent::AgentRole
    error_type::Symbol
    error_message::String
    timestamp::DateTime
    attempt_number::Int
end

FailureRecord(goal_id::UUID, agent::AgentRole, error_type::Symbol, error_message::String, attempt::Int) =
    FailureRecord(goal_id, agent, error_type, error_message, now(), attempt)
