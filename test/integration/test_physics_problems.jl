"""
Integration tests for physics problems.
"""

using Test
using Unitful

@testset "Thermodynamics" begin
    @testset "Heat Equation" begin
        # Simple heat diffusion
        T0(x) = 100.0 * sin(π * x)  # Initial: sinusoidal
        alpha = 0.01
        L = 1.0

        result = solve_heat_impl(Dict(
            :initial_temperature => T0,
            :boundary_conditions => Dict(:left => 0.0, :right => 0.0),
            :thermal_diffusivity => alpha,
            :domain => (0.0, L),
            :time_span => (0.0, 10.0),
            :nx => 50
        ))

        # Temperature should decay over time (heat escapes through boundaries)
        initial_max = maximum(result.T[1])
        final_max = maximum(result.final_temperature)
        @test final_max < initial_max
    end

    @testset "Stefan-Boltzmann Radiation" begin
        # Sun's temperature
        result = stefan_boltzmann_impl(Dict(
            :temperature => 5778u"K",
            :emissivity => 1.0,
            :area => 6.08e18u"m^2"  # Sun's surface area
        ))

        # Sun's luminosity ~3.8e26 W
        @test isapprox(ustrip(u"W", result.total_power), 3.8e26, rtol=0.1)
    end

    @testset "Blackbody Peak Wavelength" begin
        # Wien's law: λ_max = 2897.8 μm·K / T

        result = blackbody_impl(Dict(
            :temperature => 5778u"K"
        ))

        # Peak should be ~500 nm (visible light)
        @test 400e-9 < result.peak_wavelength < 600e-9
    end
end

@testset "Fluid Dynamics" begin
    @testset "Normal Shock" begin
        # Mach 2 shock
        result = shock_relations_impl(Dict(
            :mach_upstream => 2.0,
            :gamma => 1.4
        ))

        # Known relations for M1 = 2, γ = 1.4
        @test isapprox(result.mach_downstream, 0.5774, rtol=0.01)
        @test isapprox(result.pressure_ratio, 4.5, rtol=0.01)
        @test isapprox(result.temperature_ratio, 1.687, rtol=0.01)
        @test isapprox(result.density_ratio, 2.667, rtol=0.01)
    end

    @testset "Shock Strength Limits" begin
        # Very strong shock (M >> 1)
        result = shock_relations_impl(Dict(
            :mach_upstream => 10.0,
            :gamma => 1.4
        ))

        # Downstream Mach approaches sqrt((γ-1)/(2γ)) ≈ 0.378
        @test result.mach_downstream < 0.5

        # Pressure ratio approaches (2γM²-γ+1)/(γ+1)
        @test result.pressure_ratio > 100
    end
end

@testset "Quantum Mechanics" begin
    @testset "Harmonic Oscillator Energy Levels" begin
        result = qho_impl(Dict(
            :omega => 1e15,  # Typical atomic frequency
            :mass => 9.109e-31,  # Electron mass
            :n_states => 5
        ))

        # E_n = ℏω(n + 1/2)
        @test length(result.energies) == 5

        # Energy spacing should be constant
        dE = diff(result.energies)
        @test all(isapprox.(dE, dE[1], rtol=1e-10))
    end

    @testset "Ground State Energy" begin
        hbar = 1.054571817e-34
        omega = 1e15
        m = 9.109e-31

        result = qho_impl(Dict(
            :omega => omega,
            :mass => m,
            :n_states => 1
        ))

        # E_0 = ℏω/2
        E0_expected = hbar * omega / 2
        @test isapprox(result.energies[1], E0_expected, rtol=1e-10)
    end
end

@testset "Electromagnetism" begin
    @testset "Coulomb Potential" begin
        # Single point charge at origin
        charges = [(1.0, [0.0, 0.0, 0.0])]  # 1 C at origin
        points = [1.0 2.0; 0.0 0.0; 0.0 0.0]  # Points at x=1 and x=2

        result = coulomb_impl(Dict(
            :charges => charges,
            :evaluation_points => points
        ))

        # V should fall off as 1/r
        @test result.potential[1] / result.potential[2] ≈ 2.0
    end

    @testset "Doppler Effect" begin
        f0 = 1000.0  # 1 kHz
        v_source = 34.3  # 10% of sound speed, approaching

        result = doppler_impl(Dict(
            :frequency_source => f0,
            :velocity_source => v_source,
            :wave_speed => 343.0
        ))

        # Approaching source: frequency increases
        @test result.observed_frequency > f0

        # Should be ~1111 Hz (10% faster)
        @test isapprox(result.observed_frequency, 1111, rtol=0.01)
    end
end
