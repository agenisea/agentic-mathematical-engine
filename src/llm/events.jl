"""
Event Bus for real-time feedback during pipeline execution.
Uses Julia Channels for high-performance, non-blocking event streaming.
"""

using Base.Threads: @spawn, Atomic, atomic_add!

const DEFAULT_BUFFER_SIZE = 1000

"""
    EventChannel

A channel-based event bus for real-time pipeline feedback.
Supports multiple subscribers with non-blocking event emission.
"""
mutable struct EventChannel
    channel::Channel{PipelineEvent}
    subscribers::Vector{Channel{PipelineEvent}}
    subscriber_lock::ReentrantLock
    running::Atomic{Bool}
    drop_count::Atomic{Int}
    dispatcher_task::Union{Task, Nothing}

    function EventChannel(buffer_size::Int=DEFAULT_BUFFER_SIZE)
        ch = new(
            Channel{PipelineEvent}(buffer_size),
            Channel{PipelineEvent}[],
            ReentrantLock(),
            Atomic{Bool}(true),
            Atomic{Int}(0),
            nothing
        )
        # Start dispatcher in background
        ch.dispatcher_task = @spawn dispatch_loop(ch)
        return ch
    end
end

"""Fan-out events to all subscribers."""
function dispatch_loop(bus::EventChannel)
    while bus.running[]
        try
            # Wait for event with timeout to allow clean shutdown
            if isready(bus.channel)
                event = take!(bus.channel)
                # Fan out to subscribers
                lock(bus.subscriber_lock) do
                    for sub in bus.subscribers
                        if isopen(sub)
                            # Non-blocking put
                            if Base.n_avail(sub) < sub.sz_max
                                put!(sub, event)
                            end
                        end
                    end
                end
            else
                sleep(0.001)  # 1ms poll interval
            end
        catch e
            if !(e isa InvalidStateException)
                @error "EventBus dispatch error" exception=e
            end
        end
    end
end

"""Emit an event to the bus. Non-blocking by default."""
function emit!(bus::EventChannel, event::PipelineEvent; block::Bool=false)
    if !bus.running[]
        return false
    end

    if block
        put!(bus.channel, event)
        return true
    else
        # Non-blocking: try to put, increment drop count if full
        if Base.n_avail(bus.channel) < bus.channel.sz_max
            put!(bus.channel, event)
            return true
        else
            atomic_add!(bus.drop_count, 1)
            return false
        end
    end
end

"""Subscribe to events. Returns a channel that receives all events."""
function subscribe(bus::EventChannel; buffer::Int=100)::Channel{PipelineEvent}
    sub = Channel{PipelineEvent}(buffer)
    lock(bus.subscriber_lock) do
        push!(bus.subscribers, sub)
    end
    return sub
end

"""Unsubscribe from events."""
function unsubscribe(bus::EventChannel, sub::Channel{PipelineEvent})
    lock(bus.subscriber_lock) do
        filter!(s -> s !== sub, bus.subscribers)
    end
    close(sub)
end

"""Close the event bus and all subscribers."""
function close_event_bus!(bus::EventChannel)
    bus.running[] = false
    close(bus.channel)
    lock(bus.subscriber_lock) do
        for sub in bus.subscribers
            isopen(sub) && close(sub)
        end
        empty!(bus.subscribers)
    end
    # Wait for dispatcher to finish
    if bus.dispatcher_task !== nothing
        try
            wait(bus.dispatcher_task)
        catch
        end
    end
end

"""Get number of dropped events."""
dropped_count(bus::EventChannel) = bus.drop_count[]

#=============================================================================
  Convenience Emitters
=============================================================================#

"""Emit pipeline start event."""
function emit_pipeline_start!(bus::EventChannel, session_id::UUID, query::String)
    emit!(bus, PipelineEvent(
        session_id, now(), PIPELINE_START, nothing, nothing,
        Dict{Symbol, Any}(:query => query, :session_id => session_id),
        0.0,
        "Starting pipeline..."
    ))
end

"""Emit pipeline complete event."""
function emit_pipeline_complete!(bus::EventChannel, session_id::UUID, confidence::Float64)
    emit!(bus, PipelineEvent(
        session_id, now(), PIPELINE_COMPLETE, nothing, nothing,
        Dict{Symbol, Any}(:confidence => confidence),
        1.0,
        "Pipeline complete"
    ))
end

"""Emit pipeline failed event."""
function emit_pipeline_failed!(bus::EventChannel, session_id::UUID, error::String)
    emit!(bus, PipelineEvent(
        session_id, now(), PIPELINE_FAILED, nothing, nothing,
        Dict{Symbol, Any}(:error => error),
        nothing,
        "Pipeline failed: $error"
    ))
end

"""Emit agent start event."""
function emit_agent_start!(bus::EventChannel, agent::AgentRole, input_summary::String;
                           progress::Union{Float64, Nothing}=nothing)
    emit!(bus, PipelineEvent(
        uuid4(), now(), AGENT_START, agent, nothing,
        Dict{Symbol, Any}(:input => input_summary),
        progress,
        "Starting $(agent)..."
    ))
end

"""Emit agent thinking event (reasoning visibility)."""
function emit_agent_thinking!(bus::EventChannel, agent::AgentRole, thought::String)
    emit!(bus, PipelineEvent(
        uuid4(), now(), AGENT_THINKING, agent, nothing,
        Dict{Symbol, Any}(:thought => thought),
        nothing,
        thought
    ))
end

"""Emit agent complete event."""
function emit_agent_complete!(bus::EventChannel, agent::AgentRole, result_summary::String;
                              progress::Union{Float64, Nothing}=nothing,
                              data::Dict{Symbol, Any}=Dict{Symbol, Any}())
    emit!(bus, PipelineEvent(
        uuid4(), now(), AGENT_COMPLETE, agent, nothing,
        data,
        progress,
        result_summary
    ))
end

"""Emit agent failed event."""
function emit_agent_failed!(bus::EventChannel, agent::AgentRole, error::String)
    emit!(bus, PipelineEvent(
        uuid4(), now(), AGENT_FAILED, agent, nothing,
        Dict{Symbol, Any}(:error => error),
        nothing,
        "$(agent) failed: $error"
    ))
end

"""Emit goal start event."""
function emit_goal_start!(bus::EventChannel, goal_id::UUID, description::String,
                          current::Int, total::Int)
    emit!(bus, PipelineEvent(
        uuid4(), now(), GOAL_START, EXECUTOR, goal_id,
        Dict{Symbol, Any}(:description => description, :current => current, :total => total),
        0.3 + (0.5 * (current - 1) / total),
        "Goal $current/$total: $description"
    ))
end

"""Emit goal progress event."""
function emit_goal_progress!(bus::EventChannel, goal_id::UUID, current::Int, total::Int,
                             result_preview::Any=nothing)
    emit!(bus, PipelineEvent(
        uuid4(), now(), GOAL_PROGRESS, EXECUTOR, goal_id,
        Dict{Symbol, Any}(:current => current, :total => total, :preview => result_preview),
        0.3 + (0.5 * current / total),
        "Executing goal $current/$total"
    ))
end

"""Emit goal complete event."""
function emit_goal_complete!(bus::EventChannel, goal_id::UUID, result_summary::String)
    emit!(bus, PipelineEvent(
        uuid4(), now(), GOAL_COMPLETE, EXECUTOR, goal_id,
        Dict{Symbol, Any}(:result => result_summary),
        nothing,
        "Goal complete: $result_summary"
    ))
end

"""Emit goal failed event."""
function emit_goal_failed!(bus::EventChannel, goal_id::UUID, error::String)
    emit!(bus, PipelineEvent(
        uuid4(), now(), GOAL_FAILED, EXECUTOR, goal_id,
        Dict{Symbol, Any}(:error => error),
        nothing,
        "Goal failed: $error"
    ))
end

"""Emit LLM token event for reasoning visibility."""
function emit_llm_token!(bus::EventChannel, agent::AgentRole, token::String, token_num::Int)
    emit!(bus, PipelineEvent(
        uuid4(), now(), LLM_TOKEN, agent, nothing,
        Dict{Symbol, Any}(:token => token, :token_num => token_num),
        nothing,
        token
    ))
end

"""Emit verification event."""
function emit_verify!(bus::EventChannel, goal_id::UUID, status::Symbol,
                      confidence::Float64, message::String)
    event_type = status == :PASS ? VERIFY_PASS :
                 status == :WARN ? VERIFY_WARN : VERIFY_FAIL
    emit!(bus, PipelineEvent(
        uuid4(), now(), event_type, VERIFIER, goal_id,
        Dict{Symbol, Any}(:status => status, :confidence => confidence),
        nothing,
        message
    ))
end

"""Emit plan generated event."""
function emit_plan_generated!(bus::EventChannel, goal_count::Int, strategy::Symbol)
    emit!(bus, PipelineEvent(
        uuid4(), now(), PLAN_GENERATED, PLANNER, nothing,
        Dict{Symbol, Any}(:goal_count => goal_count, :strategy => strategy),
        0.3,
        "Plan: $goal_count goals using $strategy"
    ))
end

"""Emit replan triggered event."""
function emit_replan!(bus::EventChannel, goal_id::UUID, reason::String)
    emit!(bus, PipelineEvent(
        uuid4(), now(), REPLAN_TRIGGERED, PLANNER, goal_id,
        Dict{Symbol, Any}(:reason => reason),
        nothing,
        "Replanning: $reason"
    ))
end
