"""
Unit tests for tool implementations.
"""

using Test
using Unitful

@testset "Propulsion Tools" begin
    @testset "Rocket Equation" begin
        # Test delta-v calculation
        result = rocket_equation_impl(Dict(
            :isp => 450u"s",
            :mass_ratio => 2.718281828  # e
        ))

        # Δv = Isp * g0 * ln(MR) ≈ 450 * 9.81 * 1 ≈ 4415 m/s
        @test isapprox(ustrip(u"m/s", result.delta_v), 4414.5, rtol=0.01)

        # Test mass ratio calculation
        result2 = rocket_equation_impl(Dict(
            :isp => 450u"s",
            :delta_v => 4414.5u"m/s"
        ))

        @test isapprox(result2.mass_ratio, 2.718, rtol=0.01)
    end

    @testset "Hohmann Transfer" begin
        # Earth to Mars (approximate)
        r1 = 1.496e11u"m"  # 1 AU
        r2 = 2.279e11u"m"  # ~1.524 AU
        mu = 1.327e20u"m^3/s^2"

        result = hohmann_impl(Dict(:r1 => r1, :r2 => r2, :mu => mu))

        # Expected ~5.6 km/s total
        @test isapprox(ustrip(u"km/s", result.delta_v_total), 5.6, rtol=0.1)

        # Transfer time ~259 days
        @test ustrip(u"d", result.transfer_time) > 200
        @test ustrip(u"d", result.transfer_time) < 300
    end
end

@testset "Coordinate Tools" begin
    @testset "Kepler Solver" begin
        # Test with known values
        result = solve_kepler_impl(Dict(
            :mean_anomaly => π/4,
            :eccentricity => 0.5
        ))

        # Verify Kepler's equation: E - e*sin(E) = M
        E = result.eccentric_anomaly
        M = π/4
        e = 0.5
        @test isapprox(E - e*sin(E), M, atol=1e-10)
    end

    @testset "Coordinate Transform" begin
        # Cartesian to spherical
        result = transform_coordinates_impl(Dict(
            :position => [1.0, 0.0, 0.0],
            :source_frame => :cartesian,
            :target_frame => :spherical
        ))

        @test isapprox(result.position[1], 1.0, atol=1e-10)  # r = 1
        @test isapprox(result.position[2], π/2, atol=1e-10)  # theta = π/2
        @test isapprox(result.position[3], 0.0, atol=1e-10)  # phi = 0
    end
end

@testset "Matrix Tools" begin
    @testset "Eigenvalues" begin
        # Test with known eigenvalues
        A = [4.0 1.0; 2.0 3.0]  # Eigenvalues: 5, 2
        result = eigenvalues_impl(Dict(:matrix => A))

        eigenvals = sort(real.(result.eigenvalues))
        @test isapprox(eigenvals[1], 2.0, atol=1e-10)
        @test isapprox(eigenvals[2], 5.0, atol=1e-10)
    end

    @testset "Matrix Decomposition" begin
        A = [4.0 2.0; 2.0 3.0]

        # QR decomposition
        qr_result = decompose_impl(Dict(:matrix => A, :type => :qr))
        @test qr_result.type == :qr
        @test isapprox(qr_result.Q * qr_result.R, A, atol=1e-10)

        # SVD
        svd_result = decompose_impl(Dict(:matrix => A, :type => :svd))
        @test svd_result.type == :svd
        @test isapprox(svd_result.U * Diagonal(svd_result.S) * svd_result.Vt, A, atol=1e-10)
    end

    @testset "Linear System" begin
        A = [2.0 1.0; 1.0 3.0]
        b = [4.0, 5.0]

        result = solve_linear_impl(Dict(:A => A, :b => b))
        @test isapprox(A * result.solution, b, atol=1e-10)
    end
end

@testset "Verification Tools" begin
    @testset "Unit Check" begin
        result = check_units_impl(Dict(
            :expression => 5.0u"m/s",
            :expected_units => u"m/s"
        ))
        @test result.passed
    end

    @testset "Conservation Check" begin
        result = check_conservation_impl(Dict(
            :quantity => :energy,
            :initial => 100.0,
            :final => 99.5,
            :tolerance => 0.01
        ))
        @test result.passed
        @test isapprox(result.relative_deviation, 0.005, atol=0.001)
    end

    @testset "Bounds Check" begin
        result = check_bounds_impl(Dict(
            :value => 0.5,
            :physical_context => :probability
        ))
        @test result.passed

        result2 = check_bounds_impl(Dict(
            :value => 1.5,
            :physical_context => :probability
        ))
        @test !result2.passed
    end
end

@testset "Physics Tools" begin
    @testset "Stefan-Boltzmann" begin
        result = stefan_boltzmann_impl(Dict(
            :temperature => 5778u"K",  # Sun's temperature
            :emissivity => 1.0
        ))

        # Sun's power density ~63 MW/m²
        @test isapprox(ustrip(u"MW/m^2", result.power_density), 63, rtol=0.1)
    end

    @testset "Shock Relations" begin
        result = shock_relations_impl(Dict(
            :mach_upstream => 2.0,
            :gamma => 1.4
        ))

        # M2 ≈ 0.577 for M1 = 2, γ = 1.4
        @test isapprox(result.mach_downstream, 0.577, rtol=0.01)

        # Pressure ratio ≈ 4.5
        @test isapprox(result.pressure_ratio, 4.5, rtol=0.01)
    end
end
