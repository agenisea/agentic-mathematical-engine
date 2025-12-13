"""
Validation tests against known analytical results.
"""

using Test
using Unitful

@testset "Known Orbital Mechanics Results" begin
    @testset "Circular Velocity" begin
        # v_circ = sqrt(μ/r)

        # LEO (400 km)
        r = 6771e3  # m (Earth radius + 400 km)
        mu = 3.986e14  # m³/s²

        v_expected = sqrt(mu / r)  # ~7670 m/s

        @test isapprox(v_expected, 7670, rtol=0.01)
    end

    @testset "Escape Velocity" begin
        # v_esc = sqrt(2μ/r)

        # Earth surface
        r = 6371e3  # m
        mu = 3.986e14  # m³/s²

        v_esc = sqrt(2 * mu / r)  # ~11186 m/s

        ref = get_reference(:earth_escape_velocity)
        @test isapprox(v_esc, ustrip(u"m/s", ref.value), rtol=0.001)
    end

    @testset "Geostationary Orbit Radius" begin
        # For T = 24 hours: a = (μT²/4π²)^(1/3)

        T = 86164.1  # Sidereal day in seconds
        mu = 3.986e14  # m³/s²

        a = (mu * T^2 / (4π^2))^(1/3)  # ~42164 km

        ref = get_reference(:geo_radius)
        @test isapprox(a / 1000, ustrip(u"km", ref.value), rtol=0.001)
    end

    @testset "Hohmann Transfer Delta-V" begin
        # Earth to Mars

        r1 = 1.496e11  # m (1 AU)
        r2 = 2.279e11  # m (Mars orbit)
        mu = 1.327e20  # m³/s²

        result = hohmann_impl(Dict(
            :r1 => r1 * 1u"m",
            :r2 => r2 * 1u"m",
            :mu => mu * 1u"m^3/s^2"
        ))

        ref = get_reference(:earth_mars_hohmann_dv)
        @test isapprox(
            ustrip(u"km/s", result.delta_v_total),
            ustrip(u"km/s", ref.value),
            rtol=0.05
        )
    end
end

@testset "Known Physics Results" begin
    @testset "Planck's Law Peak" begin
        # Wien's displacement law: λ_max T = 2897.8 μm·K

        T = 5778  # K (Sun)
        lambda_max_expected = 2897.8e-6 / T  # ~501 nm

        result = blackbody_impl(Dict(:temperature => T * 1u"K"))

        @test isapprox(result.peak_wavelength, lambda_max_expected, rtol=0.01)
    end

    @testset "Stefan-Boltzmann Law" begin
        # P = σ T⁴

        sigma = 5.670374419e-8  # W/(m² K⁴)
        T = 5778  # K

        P_expected = sigma * T^4  # ~63.2 MW/m²

        result = stefan_boltzmann_impl(Dict(
            :temperature => T * 1u"K"
        ))

        @test isapprox(
            ustrip(u"W/m^2", result.power_density),
            P_expected,
            rtol=0.001
        )
    end

    @testset "Quantum Harmonic Oscillator" begin
        # E_n = ℏω(n + 1/2)

        hbar = 1.054571817e-34
        omega = 1e15
        m = 9.109e-31

        E0_expected = 0.5 * hbar * omega
        E1_expected = 1.5 * hbar * omega

        result = qho_impl(Dict(
            :omega => omega,
            :mass => m,
            :n_states => 2
        ))

        @test isapprox(result.energies[1], E0_expected, rtol=1e-10)
        @test isapprox(result.energies[2], E1_expected, rtol=1e-10)
    end
end

@testset "Known Mathematical Results" begin
    @testset "Matrix Exponential" begin
        # exp([0 -θ; θ 0]) = [cos(θ) -sin(θ); sin(θ) cos(θ)]

        theta = π/4
        A = [0.0 -theta; theta 0.0]

        result = matrix_exp_impl(Dict(:matrix => A))

        expected = [cos(theta) -sin(theta); sin(theta) cos(theta)]

        @test isapprox(result, expected, atol=1e-10)
    end

    @testset "Eigenvalues of Rotation" begin
        # 2D rotation matrix has eigenvalues e^±iθ

        theta = π/6
        R = [cos(theta) -sin(theta); sin(theta) cos(theta)]

        result = eigenvalues_impl(Dict(:matrix => R))

        # Eigenvalues should be on unit circle
        @test all(isapprox.(abs.(result.eigenvalues), 1.0, atol=1e-10))
    end

    @testset "SVD Rank Approximation" begin
        # Low-rank matrix should have few significant singular values

        A = [1.0 2.0 3.0; 2.0 4.0 6.0; 3.0 6.0 9.0]  # Rank 1

        result = decompose_impl(Dict(:matrix => A, :type => :svd))

        # Only one significant singular value
        @test result.S[1] > 1e-10
        @test result.S[2] < 1e-10
        @test result.S[3] < 1e-10
    end
end
