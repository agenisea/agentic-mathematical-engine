"""
Integration tests for stability analysis problems.
"""

using Test
using LinearAlgebra

@testset "Stability Analysis Integration" begin
    @testset "Simple Harmonic Oscillator" begin
        # x'' + ω²x = 0 as first order system
        # [x', v'] = [v, -ω²x]
        # Jacobian = [0 1; -ω² 0]

        omega = 1.0
        J = [0.0 1.0; -omega^2 0.0]

        result = eigenvalues_impl(Dict(:matrix => J))

        # Eigenvalues should be ±iω
        @test all(isapprox.(real.(result.eigenvalues), 0.0, atol=1e-10))
        @test any(isapprox.(abs.(imag.(result.eigenvalues)), omega, atol=1e-10))
    end

    @testset "Damped Harmonic Oscillator" begin
        # x'' + 2ζω x' + ω²x = 0
        # Jacobian = [0 1; -ω² -2ζω]

        omega = 1.0
        zeta = 0.1  # Underdamped

        J = [0.0 1.0; -omega^2 -2*zeta*omega]

        result = eigenvalues_impl(Dict(:matrix => J))

        # All eigenvalues should have negative real part (stable)
        @test all(real.(result.eigenvalues) .< 0)
        @test result.all_negative_real
    end

    @testset "Unstable System" begin
        # Simple unstable system
        J = [1.0 0.0; 0.0 -1.0]  # One positive, one negative eigenvalue

        result = eigenvalues_impl(Dict(:matrix => J))

        # Should have positive eigenvalue
        @test any(real.(result.eigenvalues) .> 0)
        @test !result.all_negative_real
    end

    @testset "Lagrange Point Stability" begin
        # L4/L5 for Sun-Earth system
        # Mass ratio μ = M_earth / (M_sun + M_earth) ≈ 3e-6

        mu = 3.0e-6
        mu_critical = (1 - sqrt(23/27)) / 2

        @test mu < mu_critical  # L4/L5 should be stable

        # For L4/L5, linearized eigenvalues are purely imaginary
        # when μ < μ_critical
    end
end

@testset "Matrix Analysis" begin
    @testset "Positive Definite Check" begin
        # Positive definite matrix
        A = [4.0 2.0; 2.0 3.0]

        result = eigenvalues_impl(Dict(:matrix => A))
        @test all(real.(result.eigenvalues) .> 0)

        # Should be able to Cholesky decompose
        chol = decompose_impl(Dict(:matrix => A, :type => :cholesky))
        @test chol.type == :cholesky
    end

    @testset "Condition Number" begin
        # Well-conditioned matrix
        A = [1.0 0.0; 0.0 1.0]
        svd_result = decompose_impl(Dict(:matrix => A, :type => :svd))

        cond = maximum(svd_result.S) / minimum(svd_result.S)
        @test cond ≈ 1.0

        # Ill-conditioned matrix
        B = [1.0 1.0; 1.0 1.0001]
        svd_result2 = decompose_impl(Dict(:matrix => B, :type => :svd))

        cond2 = maximum(svd_result2.S) / minimum(svd_result2.S)
        @test cond2 > 1000  # Large condition number
    end
end
