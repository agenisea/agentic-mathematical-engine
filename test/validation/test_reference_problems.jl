"""
Validation tests against reference problems from textbooks.
"""

using Test
using Unitful
using LinearAlgebra

@testset "Battin Reference Problems" begin
    # From "An Introduction to the Mathematics and Methods of Astrodynamics"

    @testset "Example: Kepler's Equation" begin
        # Test Kepler's equation solver with various eccentricities

        # Circular orbit (e=0)
        result0 = solve_kepler_impl(Dict(:mean_anomaly => π/3, :eccentricity => 0.0))
        @test isapprox(result0.eccentric_anomaly, π/3, atol=1e-10)
        @test isapprox(result0.true_anomaly, π/3, atol=1e-10)

        # Moderate eccentricity
        result1 = solve_kepler_impl(Dict(:mean_anomaly => π/2, :eccentricity => 0.5))
        E = result1.eccentric_anomaly
        @test isapprox(E - 0.5*sin(E), π/2, atol=1e-10)

        # High eccentricity
        result2 = solve_kepler_impl(Dict(:mean_anomaly => 1.0, :eccentricity => 0.9))
        E2 = result2.eccentric_anomaly
        @test isapprox(E2 - 0.9*sin(E2), 1.0, atol=1e-10)
    end

    @testset "Example: Vis-Viva at Various Points" begin
        # For circular orbit, v = √(μ/r) everywhere
        mu = 3.986e14  # m³/s²
        r = 7000e3  # m

        v_circ = sqrt(mu / r)

        # Vis-viva: v² = μ(2/r - 1/a)
        # For circular: a = r, so v² = μ/r
        v_visviva = sqrt(mu * (2/r - 1/r))

        @test isapprox(v_circ, v_visviva, rtol=1e-10)
    end
end

@testset "Murray & Dermott Reference Problems" begin
    # From "Solar System Dynamics"

    @testset "CR3BP Mass Ratio" begin
        # Sun-Earth mass ratio
        M_sun = 1.989e30  # kg
        M_earth = 5.972e24  # kg

        mu = M_earth / (M_sun + M_earth)

        @test isapprox(mu, 3.003e-6, rtol=0.01)
    end

    @testset "Lagrange Point Stability Criterion" begin
        # L4/L5 stable when μ < μ_crit ≈ 0.0385

        mu_crit = (1 - sqrt(23/27)) / 2

        @test isapprox(mu_crit, 0.0385, rtol=0.01)

        # Sun-Earth system is stable (μ << μ_crit)
        mu_sun_earth = 3.003e-6
        @test mu_sun_earth < mu_crit

        # Sun-Jupiter system is stable
        M_jupiter = 1.898e27
        mu_sun_jupiter = M_jupiter / (1.989e30 + M_jupiter)
        @test mu_sun_jupiter < mu_crit
    end
end

@testset "Strogatz Reference Problems" begin
    # From "Nonlinear Dynamics and Chaos"

    @testset "Saddle Point" begin
        # System: x' = x, y' = -y
        # Jacobian: [1 0; 0 -1]
        # Eigenvalues: +1, -1 → saddle

        J = [1.0 0.0; 0.0 -1.0]
        result = eigenvalues_impl(Dict(:matrix => J))

        @test any(real.(result.eigenvalues) .> 0)
        @test any(real.(result.eigenvalues) .< 0)
    end

    @testset "Stable Node" begin
        # System with both negative eigenvalues
        J = [-1.0 0.0; 0.0 -2.0]
        result = eigenvalues_impl(Dict(:matrix => J))

        @test all(real.(result.eigenvalues) .< 0)
        @test result.all_negative_real
    end

    @testset "Stable Spiral" begin
        # Complex eigenvalues with negative real part
        # Example: damped oscillator
        J = [0.0 1.0; -1.0 -0.2]
        result = eigenvalues_impl(Dict(:matrix => J))

        @test all(real.(result.eigenvalues) .< 0)
        @test !all(isreal.(result.eigenvalues))  # Complex eigenvalues
    end

    @testset "Center (Marginally Stable)" begin
        # Pure imaginary eigenvalues
        J = [0.0 1.0; -1.0 0.0]
        result = eigenvalues_impl(Dict(:matrix => J))

        @test all(isapprox.(real.(result.eigenvalues), 0.0, atol=1e-10))
        @test all(!isreal.(result.eigenvalues))
    end
end

@testset "NIST Reference Values" begin
    @testset "Physical Constants" begin
        # Speed of light
        c = 299792458.0  # m/s (exact by definition)

        # Gravitational constant
        G = 6.67430e-11  # m³/(kg·s²)

        # Planck constant
        h = 6.62607015e-34  # J·s (exact by definition)

        # These should match our Constants module
        @test Constants.c_light ≈ c
        @test isapprox(ustrip(Constants.G_const), G, rtol=1e-4)
    end

    @testset "Derived Constants" begin
        # Stefan-Boltzmann constant: σ = 2π⁵k⁴/(15h³c²)
        k = 1.380649e-23
        h = 6.62607015e-34
        c = 299792458.0

        sigma_calc = 2 * π^5 * k^4 / (15 * h^3 * c^2)

        @test isapprox(sigma_calc, 5.670374419e-8, rtol=1e-6)
    end
end

@testset "NASA Fact Sheet Values" begin
    @testset "Earth Data" begin
        earth = get_body(:earth)

        # Mass
        @test isapprox(ustrip(u"kg", earth.mass), 5.972e24, rtol=0.01)

        # Mean radius
        @test isapprox(ustrip(u"km", earth.radius), 6371, rtol=0.01)

        # Orbital period
        @test isapprox(ustrip(u"d", earth.period), 365.25, rtol=0.01)
    end

    @testset "Mars Data" begin
        mars = get_body(:mars)

        # Semi-major axis
        @test isapprox(ustrip(u"AU", mars.semi_major_axis), 1.524, rtol=0.01)

        # Eccentricity
        @test isapprox(mars.eccentricity, 0.093, rtol=0.05)

        # Orbital period
        @test isapprox(ustrip(u"d", mars.period), 687, rtol=0.01)
    end

    @testset "Jupiter Data" begin
        jupiter = get_body(:jupiter)

        # This should be the largest planet
        @test ustrip(u"kg", jupiter.mass) > ustrip(u"kg", get_body(:earth).mass) * 300
    end
end
