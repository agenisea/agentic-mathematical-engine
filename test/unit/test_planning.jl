"""
Unit tests for planning and understanding.
"""

using Test

@testset "Intent Understanding" begin
    @testset "Intent Type Detection" begin
        @test detect_intent_type("design a trajectory to mars") == TRAJECTORY_DESIGN
        @test detect_intent_type("analyze stability of l4") == STABILITY_ANALYSIS
        @test detect_intent_type("derive the rocket equation") == DERIVATION
        @test detect_intent_type("optimize fuel consumption") == OPTIMIZATION
        @test detect_intent_type("solve the heat equation") == PHYSICS_SIMULATION
        @test detect_intent_type("differentiate x^2") == SYMBOLIC_MANIPULATION
        @test detect_intent_type("hello world") == GENERAL
    end

    @testset "Entity Extraction" begin
        entities = extract_entities("Design trajectory from Earth to Mars", TRAJECTORY_DESIGN)
        @test :earth in get(entities, :bodies, Symbol[])
        @test :mars in get(entities, :bodies, Symbol[])

        entities2 = extract_entities("Use 100 km altitude", TRAJECTORY_DESIGN)
        distances = get(entities2, :distances, [])
        @test !isempty(distances)

        entities3 = extract_entities("Launch in 2026", TRAJECTORY_DESIGN)
        years = get(entities3, :years, Int[])
        @test 2026 in years
    end

    @testset "Constraint Extraction" begin
        constraints = extract_constraints("minimize fuel consumption")
        @test get(constraints, :objective, nothing) == :minimize

        constraints2 = extract_constraints("complete within 200 days")
        @test haskey(constraints2, :max_time)
    end
end

@testset "Planning" begin
    @testset "Problem Decomposition" begin
        ctx = AgentContext(
            session_id = uuid4(),
            query = "test",
            goal_stack = Goal[],
            current_plan = Plan(),
            memory = WorkingMemory(),
            tool_invocations = ToolInvocation[],
            verification_results = VerificationResult[],
            confidence = 1.0,
            history = Turn[],
            config = default_config()
        )

        intent = Intent(TRAJECTORY_DESIGN, "Design Earth-Mars trajectory")
        goals = plan_trajectory_design(intent, ctx)

        @test length(goals) >= 3
        @test any(g -> occursin("ephemeris", lowercase(g.description)), goals)
        @test any(g -> occursin("transfer", lowercase(g.description)), goals)
    end

    @testset "Plan Creation" begin
        ctx = AgentContext(
            session_id = uuid4(),
            query = "test",
            goal_stack = Goal[],
            current_plan = Plan(),
            memory = WorkingMemory(),
            tool_invocations = ToolInvocation[],
            verification_results = VerificationResult[],
            confidence = 1.0,
            history = Turn[],
            config = default_config()
        )

        intent = Intent(SYMBOLIC_MANIPULATION, "Differentiate x^2")
        plan = create_plan(intent, ctx)

        @test plan.status == PLANNING
        @test !isempty(plan.goals)
    end
end

@testset "Strategy Selection" begin
    @testset "Select Appropriate Strategy" begin
        ctx = AgentContext(
            session_id = uuid4(),
            query = "test",
            goal_stack = Goal[],
            current_plan = Plan(),
            memory = WorkingMemory(),
            tool_invocations = ToolInvocation[],
            verification_results = VerificationResult[],
            confidence = 1.0,
            history = Turn[],
            config = default_config()
        )

        intent1 = Intent(TRAJECTORY_DESIGN, "Mars mission")
        @test select_strategy(intent1, ctx) isa TrajectoryDesignStrategy

        intent2 = Intent(STABILITY_ANALYSIS, "L4 stability")
        @test select_strategy(intent2, ctx) isa StabilityAnalysisStrategy

        intent3 = Intent(DERIVATION, "Derive rocket equation")
        @test select_strategy(intent3, ctx) isa DerivationStrategy

        intent4 = Intent(GENERAL, "Hello")
        @test select_strategy(intent4, ctx) isa GeneralStrategy
    end
end
