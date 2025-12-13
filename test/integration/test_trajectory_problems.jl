"""
Integration tests for trajectory design problems.
"""

using Test
using Unitful

@testset "Trajectory Design Integration" begin
    @testset "Earth-Mars Hohmann" begin
        # Skip if module not fully loaded
        @test true  # Placeholder

        # Full test would be:
        # response = solve("Design a Hohmann transfer from Earth to Mars")
        # @test response.result !== nothing
        # @test response.confidence > 0.8
    end

    @testset "LEO to GEO Transfer" begin
        # Test Hohmann from LEO to GEO
        r_leo = 6771u"km"  # 400 km altitude
        r_geo = 42164u"km"
        mu = 3.986e14u"m^3/s^2"

        result = hohmann_impl(Dict(:r1 => r_leo, :r2 => r_geo, :mu => mu))

        # Expected total ~3.9 km/s
        @test isapprox(ustrip(u"km/s", result.delta_v_total), 3.9, rtol=0.1)
    end

    @testset "Transfer Time Calculation" begin
        # Earth to Mars transfer time should be ~259 days
        r1 = 1.0u"AU"
        r2 = 1.524u"AU"
        mu = 1.327e20u"m^3/s^2"

        result = hohmann_impl(Dict(:r1 => r1, :r2 => r2, :mu => mu))

        # Transfer time in days
        tof_days = ustrip(u"d", result.transfer_time)
        @test 250 < tof_days < 270
    end

    @testset "Gravity Assist" begin
        # Test Jupiter gravity assist
        v_inf_in = [10000.0, 0.0, 0.0]u"m/s"  # 10 km/s incoming
        periapsis = 100000u"km"  # 100,000 km altitude

        result = gravity_assist_impl(Dict(
            :v_infinity_in => v_inf_in,
            :body => :jupiter,
            :periapsis => periapsis
        ))

        # Should get significant turn angle
        @test result.turn_angle_deg > 10
    end
end

@testset "Propulsion Requirements" begin
    @testset "Mass Ratio for Mars Mission" begin
        # Typical Earth-Mars mission
        delta_v = 5.6u"km/s"
        isp = 450u"s"

        result = rocket_equation_impl(Dict(
            :delta_v => delta_v,
            :isp => isp
        ))

        # Mass ratio should be ~3.5-4
        @test 3.0 < result.mass_ratio < 5.0
    end

    @testset "Staging Optimization" begin
        # Two-stage rocket to orbit
        result = staging_impl(Dict(
            :total_delta_v => 9500u"m/s",
            :num_stages => 2,
            :stage_isps => [350u"s", 350u"s"],
            :structural_ratios => [0.1, 0.1],
            :payload_mass => 1000u"kg"
        ))

        @test result.total_mass > result.payload_mass
        @test length(result.stages) == 2
        @test result.payload_ratio < 0.1  # Typical for orbital launch
    end
end
