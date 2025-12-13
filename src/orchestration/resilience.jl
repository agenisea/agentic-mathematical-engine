"""
Resilience patterns for the LLM pipeline.
Implements circuit breakers to prevent cascade failures.
"""

module Resilience

using Dates
using Base.Threads: Atomic, atomic_add!

# Import types from parent module
using ..AgenticMathematicalEngine: AgentRole, EventType, CIRCUIT_OPEN, CIRCUIT_CLOSE,
    INTERPRETER, PLANNER, EXECUTOR, VERIFIER, EXPLAINER,
    EventChannel, emit!, PipelineEvent

export CircuitBreaker, CircuitBreakerRegistry
export is_open, record_success!, record_failure!, reset!
export can_execute, execute_with_breaker

"""
Circuit breaker states.
"""
@enum CircuitState begin
    CLOSED      # Normal operation, requests pass through
    OPEN        # Failures exceeded threshold, requests blocked
    HALF_OPEN   # Testing if service recovered
end

"""
    CircuitBreaker

Implements the circuit breaker pattern for fault tolerance.
"""
mutable struct CircuitBreaker
    name::Symbol
    state::CircuitState
    failure_count::Atomic{Int}
    success_count::Atomic{Int}
    last_failure_time::Atomic{Int64}  # Unix timestamp in ms
    last_state_change::DateTime

    # Configuration
    failure_threshold::Int
    recovery_timeout_ms::Int
    half_open_max_requests::Int

    # Statistics
    total_requests::Atomic{Int}
    total_failures::Atomic{Int}
    total_circuit_opens::Atomic{Int}

    function CircuitBreaker(
        name::Symbol;
        failure_threshold::Int=3,
        recovery_timeout_ms::Int=30000,
        half_open_max_requests::Int=1
    )
        new(
            name,
            CLOSED,
            Atomic{Int}(0),
            Atomic{Int}(0),
            Atomic{Int64}(0),
            now(),
            failure_threshold,
            recovery_timeout_ms,
            half_open_max_requests,
            Atomic{Int}(0),
            Atomic{Int}(0),
            Atomic{Int}(0)
        )
    end
end

"""Check if circuit breaker is open (blocking requests)."""
function is_open(cb::CircuitBreaker)::Bool
    if cb.state == CLOSED
        return false
    elseif cb.state == OPEN
        # Check if recovery timeout has passed
        elapsed_ms = (time_ns() ÷ 1_000_000) - cb.last_failure_time[]
        if elapsed_ms >= cb.recovery_timeout_ms
            # Transition to half-open
            cb.state = HALF_OPEN
            cb.success_count[] = 0
            cb.last_state_change = now()
            return false
        end
        return true
    else  # HALF_OPEN
        return false
    end
end

"""Check if we can execute a request."""
function can_execute(cb::CircuitBreaker)::Bool
    !is_open(cb)
end

"""Record a successful request."""
function record_success!(cb::CircuitBreaker)
    atomic_add!(cb.total_requests, 1)

    if cb.state == HALF_OPEN
        atomic_add!(cb.success_count, 1)
        if cb.success_count[] >= cb.half_open_max_requests
            # Recovered, close the circuit
            cb.state = CLOSED
            cb.failure_count[] = 0
            cb.last_state_change = now()
        end
    elseif cb.state == CLOSED
        # Reset failure count on success
        cb.failure_count[] = 0
    end
end

"""Record a failed request."""
function record_failure!(cb::CircuitBreaker)
    atomic_add!(cb.total_requests, 1)
    atomic_add!(cb.total_failures, 1)

    cb.last_failure_time[] = time_ns() ÷ 1_000_000

    if cb.state == HALF_OPEN
        # Immediately open circuit on failure in half-open state
        cb.state = OPEN
        cb.last_state_change = now()
        atomic_add!(cb.total_circuit_opens, 1)
    elseif cb.state == CLOSED
        atomic_add!(cb.failure_count, 1)
        if cb.failure_count[] >= cb.failure_threshold
            cb.state = OPEN
            cb.last_state_change = now()
            atomic_add!(cb.total_circuit_opens, 1)
        end
    end
end

"""Reset circuit breaker to closed state."""
function reset!(cb::CircuitBreaker)
    cb.state = CLOSED
    cb.failure_count[] = 0
    cb.success_count[] = 0
    cb.last_state_change = now()
end

"""Get circuit breaker statistics."""
function stats(cb::CircuitBreaker)::Dict{Symbol, Any}
    Dict{Symbol, Any}(
        :name => cb.name,
        :state => cb.state,
        :failure_count => cb.failure_count[],
        :total_requests => cb.total_requests[],
        :total_failures => cb.total_failures[],
        :total_circuit_opens => cb.total_circuit_opens[],
        :failure_rate => cb.total_requests[] > 0 ?
            cb.total_failures[] / cb.total_requests[] : 0.0
    )
end

#=============================================================================
  Circuit Breaker Registry
=============================================================================#

"""
    CircuitBreakerRegistry

Manages circuit breakers for all agents.
"""
struct CircuitBreakerRegistry
    breakers::Dict{AgentRole, CircuitBreaker}
    event_bus::Union{EventChannel, Nothing}

    function CircuitBreakerRegistry(;
        event_bus::Union{EventChannel, Nothing}=nothing,
        interpreter_threshold::Int=3,
        planner_threshold::Int=2,
        executor_threshold::Int=5,
        verifier_threshold::Int=3,
        explainer_threshold::Int=2,
        recovery_timeout_ms::Int=30000
    )
        breakers = Dict{AgentRole, CircuitBreaker}(
            INTERPRETER => CircuitBreaker(:interpreter,
                failure_threshold=interpreter_threshold,
                recovery_timeout_ms=recovery_timeout_ms),
            PLANNER => CircuitBreaker(:planner,
                failure_threshold=planner_threshold,
                recovery_timeout_ms=recovery_timeout_ms * 2),
            EXECUTOR => CircuitBreaker(:executor,
                failure_threshold=executor_threshold,
                recovery_timeout_ms=recovery_timeout_ms),
            VERIFIER => CircuitBreaker(:verifier,
                failure_threshold=verifier_threshold,
                recovery_timeout_ms=recovery_timeout_ms),
            EXPLAINER => CircuitBreaker(:explainer,
                failure_threshold=explainer_threshold,
                recovery_timeout_ms=recovery_timeout_ms)
        )
        new(breakers, event_bus)
    end
end

"""Get circuit breaker for an agent."""
function get_breaker(registry::CircuitBreakerRegistry, agent::AgentRole)::CircuitBreaker
    registry.breakers[agent]
end

"""Check if agent can execute."""
function can_execute(registry::CircuitBreakerRegistry, agent::AgentRole)::Bool
    can_execute(get_breaker(registry, agent))
end

"""Record success for an agent."""
function record_success!(registry::CircuitBreakerRegistry, agent::AgentRole)
    cb = get_breaker(registry, agent)
    was_half_open = cb.state == HALF_OPEN

    record_success!(cb)

    # Emit event if circuit closed
    if was_half_open && cb.state == CLOSED && registry.event_bus !== nothing
        emit!(registry.event_bus, PipelineEvent(
            CIRCUIT_CLOSE,
            agent=agent,
            message="Circuit closed for $(agent)"
        ))
    end
end

"""Record failure for an agent."""
function record_failure!(registry::CircuitBreakerRegistry, agent::AgentRole)
    cb = get_breaker(registry, agent)
    was_closed = cb.state == CLOSED || cb.state == HALF_OPEN

    record_failure!(cb)

    # Emit event if circuit opened
    if was_closed && cb.state == OPEN && registry.event_bus !== nothing
        emit!(registry.event_bus, PipelineEvent(
            CIRCUIT_OPEN,
            agent=agent,
            data=Dict{Symbol, Any}(:failures => cb.failure_count[]),
            message="Circuit opened for $(agent) after $(cb.failure_count[]) failures"
        ))
    end
end

"""Reset all circuit breakers."""
function reset_all!(registry::CircuitBreakerRegistry)
    for cb in values(registry.breakers)
        reset!(cb)
    end
end

"""Get statistics for all circuit breakers."""
function all_stats(registry::CircuitBreakerRegistry)::Dict{AgentRole, Dict{Symbol, Any}}
    Dict(agent => stats(cb) for (agent, cb) in registry.breakers)
end

#=============================================================================
  Execution with Circuit Breaker
=============================================================================#

"""
Execute a function with circuit breaker protection.
Returns (success, result_or_error).
"""
function execute_with_breaker(
    registry::CircuitBreakerRegistry,
    agent::AgentRole,
    f::Function
)::Tuple{Bool, Any}
    cb = get_breaker(registry, agent)

    if !can_execute(cb)
        return (false, "Circuit breaker open for $(agent)")
    end

    try
        result = f()
        record_success!(registry, agent)
        return (true, result)
    catch e
        record_failure!(registry, agent)
        return (false, e)
    end
end

end # module Resilience
