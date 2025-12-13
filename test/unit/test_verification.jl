"""
Unit tests for verification system.
"""

using Test
using Unitful

@testset "Verification System" begin
    @testset "Unit Verification" begin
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

        # Test with correct units
        result = check_unit_consistency(5.0u"km/s", Goal("Test", COMPUTE), ctx)
        @test result.passed

        # Test dimensionless
        result2 = check_unit_consistency(3.14, Goal("Test", COMPUTE), ctx)
        @test result2.passed
    end

    @testset "Bounds Verification" begin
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

        # Valid velocity
        goal = Goal("Compute delta-v", COMPUTE)
        result = check_reasonable_bounds(5000.0, goal, ctx)
        @test result.passed

        # NaN should fail
        result2 = check_reasonable_bounds(NaN, goal, ctx)
        @test !result2.passed

        # Negative mass should fail
        goal2 = Goal("Compute mass", COMPUTE)
        result3 = check_reasonable_bounds(-100.0, goal2, ctx)
        @test !result3.passed
    end

    @testset "Conservation Verification" begin
        # Energy conservation (passed)
        result = verify_conservation(:energy, 1000.0, 999.0, tolerance=0.01)
        @test result.passed

        # Energy conservation (failed)
        result2 = verify_conservation(:energy, 1000.0, 900.0, tolerance=0.01)
        @test !result2.passed

        # Momentum conservation
        result3 = verify_conservation(:momentum, [1.0, 0.0, 0.0], [0.99, 0.01, 0.0], tolerance=0.05)
        @test result3.passed
    end

    @testset "Symmetry Verification" begin
        # Symmetric matrix
        A = [1.0 2.0; 2.0 3.0]
        result = check_symmetry_impl(Dict(:matrix => A, :symmetry_type => :symmetric))
        @test result.passed

        # Non-symmetric matrix
        B = [1.0 2.0; 3.0 4.0]
        result2 = check_symmetry_impl(Dict(:matrix => B, :symmetry_type => :symmetric))
        @test !result2.passed

        # Antisymmetric matrix
        C = [0.0 1.0; -1.0 0.0]
        result3 = check_symmetry_impl(Dict(:matrix => C, :symmetry_type => :antisymmetric))
        @test result3.passed
    end

    @testset "Eigenvalue Property Verification" begin
        A = [4.0 1.0; 2.0 3.0]
        λ = 5.0
        v = [1.0, 1.0]  # Eigenvector for λ=5

        result = check_eigen_impl(Dict(
            :matrix => A,
            :eigenvalue => λ,
            :eigenvector => v
        ))
        @test result.passed

        # Wrong eigenvector
        v_wrong = [1.0, 0.0]
        result2 = check_eigen_impl(Dict(
            :matrix => A,
            :eigenvalue => λ,
            :eigenvector => v_wrong
        ))
        @test !result2.passed
    end
end

@testset "Reference Comparison" begin
    @testset "Compare with Known Values" begin
        # Earth-Mars Hohmann (known ~5.6 km/s)
        computed = 5.59u"km/s"
        result = compare_to_reference(computed, :earth_mars_hohmann_dv, tolerance=0.05)
        @test result[1] == true  # matches

        # Wrong value
        computed_wrong = 10.0u"km/s"
        result2 = compare_to_reference(computed_wrong, :earth_mars_hohmann_dv, tolerance=0.05)
        @test result2[1] == false  # doesn't match
    end

    @testset "Reference Database" begin
        ref = get_reference(:earth_escape_velocity)
        @test ref !== nothing
        @test ref.value ≈ 11.186u"km/s"

        # Unknown reference
        ref2 = get_reference(:nonexistent)
        @test ref2 === nothing
    end
end
