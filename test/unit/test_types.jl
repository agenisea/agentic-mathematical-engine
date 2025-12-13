"""
Unit tests for type definitions.
"""

using Test
using UUIDs

@testset "Goal Types" begin
    @testset "Goal Creation" begin
        goal = Goal("Test goal", COMPUTE)
        @test goal.status == PENDING
        @test goal.type == COMPUTE
        @test goal.attempts == 0
        @test goal.result === nothing
    end

    @testset "Goal State Transitions" begin
        goal = Goal("Test goal", COMPUTE)

        # Start goal
        start!(goal)
        @test goal.status == IN_PROGRESS
        @test goal.attempts == 1

        # Complete goal
        complete!(goal, 42)
        @test goal.status == COMPLETED
        @test goal.result == 42

        # Another goal for failure testing
        goal2 = Goal("Test goal 2", COMPUTE, max_attempts=2)

        start!(goal2)
        fail!(goal2, "Error")
        @test goal2.status == PENDING  # Can retry
        @test goal2.error == "Error"

        start!(goal2)
        fail!(goal2, "Error again")
        @test goal2.status == FAILED  # Max attempts reached
    end

    @testset "Goal Dependencies" begin
        g1 = Goal("First", COMPUTE)
        g2 = Goal("Second", COMPUTE, dependencies=[g1.id])

        completed_set = Set{UUID}()
        @test !can_start(g2, completed_set)

        push!(completed_set, g1.id)
        @test can_start(g2, completed_set)
    end
end

@testset "Plan Types" begin
    @testset "Plan Creation" begin
        plan = Plan()
        @test plan.status == PLANNING
        @test isempty(plan.goals)
        @test plan.revisions == 0
    end

    @testset "Plan Operations" begin
        plan = Plan()

        g1 = Goal("Goal 1", COMPUTE)
        g2 = Goal("Goal 2", COMPUTE)

        add_goal!(plan, g1)
        add_goal!(plan, g2)

        @test length(plan.goals) == 2
        @test length(plan.execution_order) == 2

        ready!(plan)
        @test plan.status == READY
        @test plan.current_index == 1

        @test !is_complete(plan)
    end
end

@testset "Working Memory" begin
    @testset "Memory Operations" begin
        mem = WorkingMemory()

        remember!(mem, :x, 42)
        @test recall(mem, :x) == 42
        @test recall(mem, :y, default=0) == 0
        @test has_memory(mem, :x)
        @test !has_memory(mem, :y)
    end

    @testset "Assumptions" begin
        mem = WorkingMemory()

        assume!(mem, "Circular orbits", "Simplification")
        @test length(mem.assumptions) == 1
        @test mem.assumptions[1].statement == "Circular orbits"
    end

    @testset "Decision Points" begin
        mem = WorkingMemory()

        record_decision!(mem, "Choose method", :A, [:B, :C], "A is faster")
        @test length(mem.decision_points) == 1

        bt = backtrack!(mem)
        @test bt !== nothing
        @test bt.next_choice == :B
        @test mem.backtrack_count == 1
    end
end

@testset "Tool Types" begin
    @testset "Tool Definition" begin
        tool = ToolDefinition(
            :test_tool,
            "A test tool",
            SYMBOLIC,
            [ParameterDef(:x, Float64, true, "Input x")],
            ReturnDef(Float64, "Output"),
            Function[],
            Function[],
            FAST,
            false,
            false,
            inputs -> inputs[:x] * 2
        )

        @test tool.name == :test_tool
        @test tool.domain == SYMBOLIC
        @test tool.typical_runtime == FAST
    end

    @testset "Tool Registry" begin
        registry = ToolRegistry()

        tool = ToolDefinition(
            :test_tool,
            "A test tool",
            SYMBOLIC,
            ParameterDef[],
            ReturnDef(Any, "Output"),
            Function[], Function[], FAST, false, false,
            inputs -> nothing
        )

        register!(registry, tool)
        @test get_tool(registry, :test_tool) !== nothing
        @test :test_tool in list_tools(registry)
    end
end

@testset "Result Types" begin
    @testset "Verification Result" begin
        vr = VerificationResult(true, :units, "Units OK")
        @test vr.passed
        @test vr.method == :units
    end

    @testset "Agent Config" begin
        config = default_config()
        @test config.max_tool_calls > 0
        @test config.verification_level in [:minimal, :standard, :thorough]
    end
end
