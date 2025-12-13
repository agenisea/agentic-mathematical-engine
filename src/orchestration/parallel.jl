"""
Parallel execution engine for the multi-agent pipeline.
Implements DAG-based scheduling with configurable concurrency.
"""

module Parallel

using UUIDs
using Dates
using Base.Threads

# Import from parent module
using ..AgenticMathematicalEngine: GoalNode, GoalType, VerificationVerdict,
    PipelineEvent, EventType, AgentRole, EventChannel,
    VERIFY, EXECUTOR, VERIFIER,
    emit_goal_start!, emit_goal_progress!, emit_goal_complete!, emit_goal_failed!

export ParallelConfig, ParallelExecutor, ThreadSafeMemory, GoalTracker,
    execute_parallel!, can_parallelize, get_ready_goals, build_parallel_batches,
    mark_complete!, mark_failed!, set_verification!, snapshot, to_dict,
    get_status, get_error, get_verification, get_all_verifications,
    GoalExecutionStatus,
    GOAL_PENDING, GOAL_READY, GOAL_RUNNING, GOAL_COMPLETED, GOAL_FAILED, GOAL_CANCELLED

#=============================================================================
  Thread-Safe Working Memory
=============================================================================#

"""
    ThreadSafeMemory

Thread-safe wrapper around working memory for parallel goal execution.
Uses ReentrantLock for safe concurrent read/write access.
"""
mutable struct ThreadSafeMemory
    data::Dict{UUID, Any}
    lock::ReentrantLock

    ThreadSafeMemory() = new(Dict{UUID, Any}(), ReentrantLock())
end

"""Get a value from memory (thread-safe)."""
function Base.get(mem::ThreadSafeMemory, key::UUID, default=nothing)
    lock(mem.lock) do
        get(mem.data, key, default)
    end
end

"""Set a value in memory (thread-safe)."""
function Base.setindex!(mem::ThreadSafeMemory, value, key::UUID)
    lock(mem.lock) do
        mem.data[key] = value
    end
end

"""Check if key exists (thread-safe)."""
function Base.haskey(mem::ThreadSafeMemory, key::UUID)
    lock(mem.lock) do
        haskey(mem.data, key)
    end
end

"""Get all keys (thread-safe snapshot)."""
function Base.keys(mem::ThreadSafeMemory)
    lock(mem.lock) do
        collect(keys(mem.data))
    end
end

"""Get all values (thread-safe snapshot)."""
function Base.values(mem::ThreadSafeMemory)
    lock(mem.lock) do
        collect(values(mem.data))
    end
end

"""Get data snapshot (thread-safe copy)."""
function snapshot(mem::ThreadSafeMemory)::Dict{UUID, Any}
    lock(mem.lock) do
        copy(mem.data)
    end
end

"""Convert to regular Dict."""
function to_dict(mem::ThreadSafeMemory)::Dict{UUID, Any}
    snapshot(mem)
end

#=============================================================================
  Parallel Execution Configuration
=============================================================================#

"""
    ParallelConfig

Configuration for parallel goal execution.
"""
struct ParallelConfig
    max_concurrent_goals::Int       # Maximum goals running in parallel
    max_concurrent_tools::Int       # Maximum tool invocations in parallel
    enable_parallel_verification::Bool  # Verify in parallel with next goal
    task_timeout_ms::Int           # Timeout per task in milliseconds
    use_threads::Bool              # Use threads (true) vs tasks (false)
    batch_size::Int                # Max goals to schedule per batch

    function ParallelConfig(;
        max_concurrent_goals::Int=4,
        max_concurrent_tools::Int=2,
        enable_parallel_verification::Bool=true,
        task_timeout_ms::Int=30000,
        use_threads::Bool=false,  # Tasks are safer for IO-bound work
        batch_size::Int=8
    )
        new(
            max_concurrent_goals,
            max_concurrent_tools,
            enable_parallel_verification,
            task_timeout_ms,
            use_threads,
            batch_size
        )
    end
end

"""Default parallel configuration."""
function default_parallel_config()
    ParallelConfig()
end

#=============================================================================
  Goal Status Tracking
=============================================================================#

"""
    GoalState

Execution state for a single goal.
"""
@enum GoalExecutionStatus begin
    GOAL_PENDING
    GOAL_READY
    GOAL_RUNNING
    GOAL_COMPLETED
    GOAL_FAILED
    GOAL_CANCELLED
end

"""
    GoalTracker

Tracks execution state for all goals in a plan.
"""
mutable struct GoalTracker
    goals::Vector{GoalNode}
    status::Dict{UUID, GoalExecutionStatus}
    results::ThreadSafeMemory
    errors::Dict{UUID, String}
    verification::Dict{UUID, VerificationVerdict}
    start_times::Dict{UUID, DateTime}
    end_times::Dict{UUID, DateTime}
    lock::ReentrantLock

    function GoalTracker(goals::Vector{GoalNode})
        status = Dict{UUID, GoalExecutionStatus}()
        for goal in goals
            status[goal.id] = GOAL_PENDING
        end

        new(
            goals,
            status,
            ThreadSafeMemory(),
            Dict{UUID, String}(),
            Dict{UUID, VerificationVerdict}(),
            Dict{UUID, DateTime}(),
            Dict{UUID, DateTime}(),
            ReentrantLock()
        )
    end
end

"""Get goal by ID."""
function get_goal(tracker::GoalTracker, id::UUID)::Union{GoalNode, Nothing}
    idx = findfirst(g -> g.id == id, tracker.goals)
    idx === nothing ? nothing : tracker.goals[idx]
end

"""Check if all dependencies are complete."""
function dependencies_satisfied(tracker::GoalTracker, goal::GoalNode)::Bool
    lock(tracker.lock) do
        all(tracker.status[dep] == GOAL_COMPLETED for dep in goal.dependencies)
    end
end

"""Get goals ready to execute (all dependencies met)."""
function get_ready_goals(tracker::GoalTracker)::Vector{GoalNode}
    lock(tracker.lock) do
        ready = GoalNode[]
        for goal in tracker.goals
            if tracker.status[goal.id] == GOAL_PENDING
                if isempty(goal.dependencies) ||
                   all(tracker.status[dep] == GOAL_COMPLETED for dep in goal.dependencies)
                    push!(ready, goal)
                end
            end
        end
        ready
    end
end

"""Mark goal as running."""
function mark_running!(tracker::GoalTracker, goal_id::UUID)
    lock(tracker.lock) do
        tracker.status[goal_id] = GOAL_RUNNING
        tracker.start_times[goal_id] = now()
    end
end

"""Mark goal as complete with result."""
function mark_complete!(tracker::GoalTracker, goal_id::UUID, result)
    lock(tracker.lock) do
        tracker.status[goal_id] = GOAL_COMPLETED
        tracker.end_times[goal_id] = now()
    end
    tracker.results[goal_id] = result
end

"""Mark goal as failed with error."""
function mark_failed!(tracker::GoalTracker, goal_id::UUID, error::String)
    lock(tracker.lock) do
        tracker.status[goal_id] = GOAL_FAILED
        tracker.errors[goal_id] = error
        tracker.end_times[goal_id] = now()
    end
end

"""Store verification result."""
function set_verification!(tracker::GoalTracker, goal_id::UUID, verdict::VerificationVerdict)
    lock(tracker.lock) do
        tracker.verification[goal_id] = verdict
    end
end

"""Get status for a goal (thread-safe)."""
function get_status(tracker::GoalTracker, goal_id::UUID)::Union{GoalExecutionStatus, Nothing}
    lock(tracker.lock) do
        get(tracker.status, goal_id, nothing)
    end
end

"""Get error message for a goal (thread-safe)."""
function get_error(tracker::GoalTracker, goal_id::UUID)::Union{String, Nothing}
    lock(tracker.lock) do
        get(tracker.errors, goal_id, nothing)
    end
end

"""Get verification result for a goal (thread-safe)."""
function get_verification(tracker::GoalTracker, goal_id::UUID)::Union{VerificationVerdict, Nothing}
    lock(tracker.lock) do
        get(tracker.verification, goal_id, nothing)
    end
end

"""Get all verification results (thread-safe copy)."""
function get_all_verifications(tracker::GoalTracker)::Dict{UUID, VerificationVerdict}
    lock(tracker.lock) do
        copy(tracker.verification)
    end
end

"""Check if all goals are done (completed or failed)."""
function all_done(tracker::GoalTracker)::Bool
    lock(tracker.lock) do
        all(s in (GOAL_COMPLETED, GOAL_FAILED, GOAL_CANCELLED)
            for s in values(tracker.status))
    end
end

"""Check if any goal has failed."""
function any_failed(tracker::GoalTracker)::Bool
    lock(tracker.lock) do
        any(s == GOAL_FAILED for s in values(tracker.status))
    end
end

"""Get count of running goals."""
function running_count(tracker::GoalTracker)::Int
    lock(tracker.lock) do
        count(s == GOAL_RUNNING for s in values(tracker.status))
    end
end

"""Get count of completed goals."""
function completed_count(tracker::GoalTracker)::Int
    lock(tracker.lock) do
        count(s == GOAL_COMPLETED for s in values(tracker.status))
    end
end

#=============================================================================
  Parallel Executor
=============================================================================#

"""
    ParallelExecutor

Manages parallel execution of goals with DAG-based scheduling.
"""
struct ParallelExecutor
    config::ParallelConfig
    event_bus::Union{EventChannel, Nothing}

    ParallelExecutor(;
        config::ParallelConfig=default_parallel_config(),
        event_bus::Union{EventChannel, Nothing}=nothing
    ) = new(config, event_bus)
end

"""
Check if a plan can benefit from parallel execution.
Returns true if there are independent goals that can run concurrently.
"""
function can_parallelize(goals::Vector{GoalNode})::Bool
    if length(goals) <= 1
        return false
    end

    # Build dependency graph
    has_deps = Dict{UUID, Bool}()
    for goal in goals
        has_deps[goal.id] = !isempty(goal.dependencies)
    end

    # Count goals with no dependencies (can start immediately)
    independent_count = count(!v for v in values(has_deps))

    # Can parallelize if multiple goals can start together
    # or if there are goals at the same "level" in the DAG
    return independent_count > 1 || has_parallel_levels(goals)
end

"""Check if DAG has parallel levels (multiple goals at same depth)."""
function has_parallel_levels(goals::Vector{GoalNode})::Bool
    # Calculate depth for each goal
    goal_map = Dict(g.id => g for g in goals)
    depths = Dict{UUID, Int}()

    function calc_depth(id::UUID)::Int
        if haskey(depths, id)
            return depths[id]
        end

        goal = get(goal_map, id, nothing)
        if goal === nothing || isempty(goal.dependencies)
            depths[id] = 0
            return 0
        end

        max_dep_depth = maximum(calc_depth(dep) for dep in goal.dependencies)
        depths[id] = max_dep_depth + 1
        return depths[id]
    end

    for goal in goals
        calc_depth(goal.id)
    end

    # Count goals at each depth
    depth_counts = Dict{Int, Int}()
    for d in values(depths)
        depth_counts[d] = get(depth_counts, d, 0) + 1
    end

    # Has parallel levels if any depth has more than 1 goal
    any(c > 1 for c in values(depth_counts))
end

"""
Execute goals in parallel using DAG-based scheduling.

# Arguments
- `executor`: The parallel executor
- `tracker`: Goal tracker with goals to execute
- `execute_fn`: Function to execute a single goal, signature: (GoalNode, Dict{UUID,Any}) -> Any
- `verify_fn`: Optional function to verify results, signature: (GoalNode, Any) -> VerificationVerdict

# Returns
- `true` if all goals completed successfully, `false` otherwise
"""
function execute_parallel!(
    executor::ParallelExecutor,
    tracker::GoalTracker,
    execute_fn::Function;
    verify_fn::Union{Function, Nothing}=nothing
)::Bool

    config = executor.config
    bus = executor.event_bus
    total_goals = length(tracker.goals)

    # Task pool for managing concurrent execution
    running_tasks = Dict{UUID, Task}()

    while !all_done(tracker)
        # Get goals ready to run
        ready = get_ready_goals(tracker)

        if isempty(ready) && running_count(tracker) == 0
            # Deadlock detection - no ready goals and nothing running
            if !all_done(tracker)
                @warn "Parallel execution deadlock detected"
                return false
            end
            break
        end

        # Limit concurrent goals
        available_slots = config.max_concurrent_goals - running_count(tracker)
        goals_to_start = ready[1:min(length(ready), available_slots, config.batch_size)]

        # Start tasks for ready goals
        for goal in goals_to_start
            mark_running!(tracker, goal.id)

            if bus !== nothing
                goal_idx = findfirst(g -> g.id == goal.id, tracker.goals)
                emit_goal_start!(bus, goal.id, goal.description, goal_idx, total_goals)
            end

            # Create execution task
            task = @async begin
                try
                    # Get memory snapshot for this goal
                    memory_snapshot = snapshot(tracker.results)

                    # Execute the goal
                    result = execute_fn(goal, memory_snapshot)

                    if result === nothing
                        mark_failed!(tracker, goal.id, "Execution returned nothing")
                        if bus !== nothing
                            emit_goal_failed!(bus, goal.id, "Execution failed")
                        end
                        return
                    end

                    # Store result
                    mark_complete!(tracker, goal.id, result)

                    # Verify if needed (can run in parallel with next goals)
                    if verify_fn !== nothing &&
                       (goal.type == VERIFY || goal.verification_type !== nothing)

                        if config.enable_parallel_verification
                            # Fire-and-forget verification (updates tracker async)
                            @async begin
                                try
                                    verdict = verify_fn(goal, result)
                                    set_verification!(tracker, goal.id, verdict)
                                catch e
                                    @warn "Verification failed" goal_id=goal.id error=e
                                end
                            end
                        else
                            # Synchronous verification
                            verdict = verify_fn(goal, result)
                            set_verification!(tracker, goal.id, verdict)
                        end
                    end

                    if bus !== nothing
                        emit_goal_complete!(bus, goal.id, "Completed")
                        emit_goal_progress!(bus, goal.id,
                            completed_count(tracker), total_goals, result)
                    end

                catch e
                    error_msg = string(e)
                    mark_failed!(tracker, goal.id, error_msg)
                    if bus !== nothing
                        emit_goal_failed!(bus, goal.id, error_msg)
                    end
                end
            end

            running_tasks[goal.id] = task
        end

        # Wait for at least one task to complete before checking for more
        if !isempty(running_tasks)
            # Find completed tasks
            completed_ids = UUID[]
            for (id, task) in running_tasks
                if istaskdone(task)
                    push!(completed_ids, id)
                end
            end

            # Remove completed tasks
            for id in completed_ids
                delete!(running_tasks, id)
            end

            # If no tasks completed, yield and retry
            if isempty(completed_ids) && !isempty(running_tasks)
                # Wait for any task to complete
                sleep(0.001)  # Small yield to allow task switching
            end
        end
    end

    # Wait for any remaining verification tasks
    sleep(0.01)

    return !any_failed(tracker)
end

#=============================================================================
  Utility Functions
=============================================================================#

"""
Build execution order respecting dependencies but maximizing parallelism.
Returns batches of goals that can run concurrently.
"""
function build_parallel_batches(goals::Vector{GoalNode})::Vector{Vector{GoalNode}}
    goal_map = Dict(g.id => g for g in goals)
    executed = Set{UUID}()
    batches = Vector{GoalNode}[]

    while length(executed) < length(goals)
        # Find all goals whose dependencies are satisfied
        batch = GoalNode[]
        for goal in goals
            if goal.id ∉ executed
                if isempty(goal.dependencies) ||
                   all(dep in executed for dep in goal.dependencies)
                    push!(batch, goal)
                end
            end
        end

        if isempty(batch)
            @warn "Cannot build more batches - possible cyclic dependency"
            break
        end

        push!(batches, batch)
        for goal in batch
            push!(executed, goal.id)
        end
    end

    return batches
end

"""
Calculate maximum parallelism degree for a set of goals.
Returns the maximum number of goals that could theoretically run at once.
"""
function max_parallelism(goals::Vector{GoalNode})::Int
    batches = build_parallel_batches(goals)
    isempty(batches) ? 0 : maximum(length(b) for b in batches)
end

"""
Estimate speedup from parallel execution.
Returns estimated speedup factor (1.0 = no speedup).
"""
function estimate_speedup(goals::Vector{GoalNode})::Float64
    if length(goals) <= 1
        return 1.0
    end

    batches = build_parallel_batches(goals)
    if isempty(batches)
        return 1.0
    end

    # Sequential time = number of goals
    sequential = length(goals)

    # Parallel time = number of batches (assuming uniform goal duration)
    parallel = length(batches)

    return sequential / parallel
end

end # module Parallel
