"""
Unit tests for parallel execution module.
"""

using Test
using UUIDs
using AgenticMathematicalEngine
using AgenticMathematicalEngine: GoalNode, GoalType, COMPUTE, VERIFY
import AgenticMathematicalEngine.Parallel
using AgenticMathematicalEngine.Parallel: ParallelConfig, ParallelExecutor, ThreadSafeMemory, GoalTracker,
    execute_parallel!, can_parallelize, get_ready_goals, build_parallel_batches,
    mark_complete!, mark_failed!, set_verification!, snapshot, to_dict,
    get_status, get_error, get_verification, get_all_verifications,
    GoalExecutionStatus,
    GOAL_PENDING, GOAL_READY, GOAL_RUNNING, GOAL_COMPLETED, GOAL_FAILED, GOAL_CANCELLED

@testset "Parallel Execution Tests" begin

    @testset "ThreadSafeMemory" begin
        mem = ThreadSafeMemory()

        # Test basic operations
        id1 = uuid4()
        id2 = uuid4()

        mem[id1] = "value1"
        mem[id2] = Dict(:a => 1, :b => 2)

        @test get(mem, id1, nothing) == "value1"
        @test get(mem, id2, nothing) == Dict(:a => 1, :b => 2)
        @test get(mem, uuid4(), "default") == "default"

        @test haskey(mem, id1)
        @test !haskey(mem, uuid4())

        # Test snapshot
        snap = snapshot(mem)
        @test snap isa Dict{UUID, Any}
        @test length(snap) == 2

        # Test concurrent access (basic)
        results = Channel{Int}(100)
        @sync begin
            for i in 1:10
                @async begin
                    id = uuid4()
                    mem[id] = i
                    val = get(mem, id, 0)
                    put!(results, val)
                end
            end
        end
        close(results)
        @test length(collect(results)) == 10
    end

    @testset "GoalNode DAG Analysis" begin
        # Create a simple DAG:
        #   A   B
        #    \ /
        #     C
        #     |
        #     D
        id_a = uuid4()
        id_b = uuid4()
        id_c = uuid4()
        id_d = uuid4()

        # Use positional constructor: (id, description, type, tool_hint, dependencies, expected_outputs, verification_type)
        goal_a = GoalNode(id_a, "Goal A", COMPUTE, nothing, UUID[], Symbol[], nothing)
        goal_b = GoalNode(id_b, "Goal B", COMPUTE, nothing, UUID[], Symbol[], nothing)
        goal_c = GoalNode(id_c, "Goal C", COMPUTE, nothing, [id_a, id_b], Symbol[], nothing)
        goal_d = GoalNode(id_d, "Goal D", COMPUTE, nothing, [id_c], Symbol[], nothing)

        goals = [goal_a, goal_b, goal_c, goal_d]

        # Test parallelization detection
        @test can_parallelize(goals) == true

        # Test batch building
        batches = build_parallel_batches(goals)
        @test length(batches) == 3  # [A,B], [C], [D]
        @test length(batches[1]) == 2  # A and B can run in parallel
        @test length(batches[2]) == 1  # C depends on A,B
        @test length(batches[3]) == 1  # D depends on C
    end

    @testset "GoalTracker" begin
        id_a = uuid4()
        id_b = uuid4()

        goal_a = GoalNode(id_a, "Goal A", COMPUTE, nothing, UUID[], Symbol[], nothing)
        goal_b = GoalNode(id_b, "Goal B", COMPUTE, nothing, [id_a], Symbol[], nothing)

        tracker = GoalTracker([goal_a, goal_b])

        # Initial state
        @test get_status(tracker, id_a) == GOAL_PENDING
        @test get_status(tracker, id_b) == GOAL_PENDING

        # Get ready goals (only A should be ready)
        ready = get_ready_goals(tracker)
        @test length(ready) == 1
        @test ready[1].id == id_a

        # Mark A as complete
        mark_complete!(tracker, id_a, "result_a")
        @test get_status(tracker, id_a) == GOAL_COMPLETED
        @test get(tracker.results, id_a, nothing) == "result_a"

        # Now B should be ready
        ready = get_ready_goals(tracker)
        @test length(ready) == 1
        @test ready[1].id == id_b

        # Mark B as failed
        mark_failed!(tracker, id_b, "test error")
        @test get_status(tracker, id_b) == GOAL_FAILED
        @test get_error(tracker, id_b) == "test error"
    end

    @testset "Parallel Execution" begin
        # Create independent goals
        id_a = uuid4()
        id_b = uuid4()
        id_c = uuid4()

        goal_a = GoalNode(id_a, "Goal A", COMPUTE, nothing, UUID[], Symbol[], nothing)
        goal_b = GoalNode(id_b, "Goal B", COMPUTE, nothing, UUID[], Symbol[], nothing)
        goal_c = GoalNode(id_c, "Goal C", COMPUTE, nothing, [id_a, id_b], Symbol[], nothing)

        goals = [goal_a, goal_b, goal_c]
        tracker = GoalTracker(goals)

        # Create executor
        config = ParallelConfig(max_concurrent_goals=2)
        executor = ParallelExecutor(config=config)

        # Track execution order
        execution_order = String[]
        execution_lock = ReentrantLock()

        function execute_fn(goal::GoalNode, memory::Dict{UUID, Any})
            lock(execution_lock) do
                push!(execution_order, goal.description)
            end
            sleep(0.01)  # Simulate work
            return "result_$(goal.description)"
        end

        # Execute
        success = execute_parallel!(executor, tracker, execute_fn)

        @test success == true
        @test get_status(tracker, id_a) == GOAL_COMPLETED
        @test get_status(tracker, id_b) == GOAL_COMPLETED
        @test get_status(tracker, id_c) == GOAL_COMPLETED

        # C should be last (depends on A and B)
        @test execution_order[end] == "Goal C"
    end

    @testset "Speedup Estimation" begin
        # Linear chain: no parallelism
        id1, id2, id3 = uuid4(), uuid4(), uuid4()
        linear_goals = [
            GoalNode(id1, "G1", COMPUTE, nothing, UUID[], Symbol[], nothing),
            GoalNode(id2, "G2", COMPUTE, nothing, [id1], Symbol[], nothing),
            GoalNode(id3, "G3", COMPUTE, nothing, [id2], Symbol[], nothing)
        ]

        @test Parallel.estimate_speedup(linear_goals) ≈ 1.0

        # Fully parallel: max parallelism
        parallel_goals = [
            GoalNode(uuid4(), "P1", COMPUTE, nothing, UUID[], Symbol[], nothing),
            GoalNode(uuid4(), "P2", COMPUTE, nothing, UUID[], Symbol[], nothing),
            GoalNode(uuid4(), "P3", COMPUTE, nothing, UUID[], Symbol[], nothing)
        ]

        @test Parallel.estimate_speedup(parallel_goals) ≈ 3.0

        # Mixed: some parallelism
        id_a, id_b, id_c = uuid4(), uuid4(), uuid4()
        mixed_goals = [
            GoalNode(id_a, "A", COMPUTE, nothing, UUID[], Symbol[], nothing),
            GoalNode(id_b, "B", COMPUTE, nothing, UUID[], Symbol[], nothing),
            GoalNode(id_c, "C", COMPUTE, nothing, [id_a, id_b], Symbol[], nothing)
        ]

        @test Parallel.estimate_speedup(mixed_goals) ≈ 1.5
    end

    @testset "Single Goal (No Parallelism)" begin
        goal = GoalNode(uuid4(), "Single", COMPUTE, nothing, UUID[], Symbol[], nothing)

        @test can_parallelize([goal]) == false
        @test Parallel.estimate_speedup([goal]) ≈ 1.0
    end

    @testset "ParallelConfig" begin
        config = ParallelConfig(
            max_concurrent_goals=8,
            max_concurrent_tools=4,
            enable_parallel_verification=false,
            task_timeout_ms=60000
        )

        @test config.max_concurrent_goals == 8
        @test config.max_concurrent_tools == 4
        @test config.enable_parallel_verification == false
        @test config.task_timeout_ms == 60000

        # Default config
        default = Parallel.default_parallel_config()
        @test default.max_concurrent_goals == 4
        @test default.enable_parallel_verification == true
    end

end
