#=
Trajectory Design Examples
===========================

This file demonstrates the agentic mathematical engine's capabilities
for orbital mechanics and mission design problems.

These examples showcase:
- Hohmann transfer calculations
- Lambert problem solving
- Gravity assist trajectory design
- Delta-v budget optimization
- Multi-stage rocket design
=#

using AgenticMathematicalEngine
using Unitful

println("=" ^ 60)
println("  TRAJECTORY DESIGN EXAMPLES")
println("  Scientific Reasoning Engine")
println("=" ^ 60)

# =============================================================================
# Example 1: Basic Hohmann Transfer (LEO to GEO)
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 1: Hohmann Transfer - LEO to GEO")
println("=" ^ 60)

println("""
Problem: Design a Hohmann transfer from Low Earth Orbit (400 km altitude)
to Geostationary Earth Orbit (35,786 km altitude).

This is a classic two-impulse transfer orbit problem.
""")

# Using the agentic engine with natural language
response = solve("Design a Hohmann transfer from LEO at 400 km altitude to GEO")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")
println("Execution time: ", response.execution_time_ms, " ms")
println("\nExplanation:")
println(response.explanation.summary)

# Direct tool usage for comparison
println("\n--- Direct calculation ---")

# Constants
R_earth = 6.371e6u"m"           # Earth radius
mu_earth = 3.986e14u"m^3/s^2"   # Earth gravitational parameter

r1 = R_earth + 400e3u"m"        # LEO radius
r2 = R_earth + 35786e3u"m"      # GEO radius

# Hohmann transfer calculation (manual for verification)
v1_circ = sqrt(mu_earth / r1)
v2_circ = sqrt(mu_earth / r2)

a_transfer = (r1 + r2) / 2
v1_transfer = sqrt(mu_earth * (2/r1 - 1/a_transfer))
v2_transfer = sqrt(mu_earth * (2/r2 - 1/a_transfer))

dv1 = abs(v1_transfer - v1_circ)
dv2 = abs(v2_circ - v2_transfer)
dv_total = dv1 + dv2

T_transfer = pi * sqrt(ustrip(u"m", a_transfer)^3 / ustrip(u"m^3/s^2", mu_earth))

println("Manual verification:")
println("  Δv₁ (departure):  ", round(u"km/s", dv1, digits=3))
println("  Δv₂ (arrival):    ", round(u"km/s", dv2, digits=3))
println("  Δv_total:         ", round(u"km/s", dv_total, digits=3))
println("  Transfer time:    ", round(T_transfer / 3600, digits=2), " hours")

# =============================================================================
# Example 2: Interplanetary Transfer - Earth to Mars
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 2: Earth to Mars Hohmann Transfer")
println("=" ^ 60)

println("""
Problem: Design a minimum-energy Hohmann transfer from Earth to Mars.
This is a simplified calculation assuming circular, coplanar orbits.
""")

response = solve("""
Design a Hohmann transfer from Earth orbit to Mars orbit.
Use circular orbit approximations for both planets.
Calculate the required delta-v and transfer time.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Direct calculation ---")

mu_sun = 1.327e20u"m^3/s^2"     # Sun gravitational parameter
r_earth = 1.496e11u"m"          # Earth orbital radius (1 AU)
r_mars = 2.279e11u"m"           # Mars orbital radius (1.52 AU)

# Earth and Mars circular velocities
v_earth = sqrt(mu_sun / r_earth)
v_mars = sqrt(mu_sun / r_mars)

# Transfer orbit
a_transfer_mars = (r_earth + r_mars) / 2
v_dep = sqrt(mu_sun * (2/r_earth - 1/a_transfer_mars))
v_arr = sqrt(mu_sun * (2/r_mars - 1/a_transfer_mars))

# Delta-v's (heliocentric)
dv_departure_helio = abs(v_dep - v_earth)
dv_arrival_helio = abs(v_mars - v_arr)

# Transfer time
T_mars = pi * sqrt(ustrip(u"m", a_transfer_mars)^3 / ustrip(u"m^3/s^2", mu_sun))

println("Earth to Mars Hohmann Transfer:")
println("  Heliocentric Δv at departure: ", round(u"km/s", dv_departure_helio, digits=3))
println("  Heliocentric Δv at arrival:   ", round(u"km/s", dv_arrival_helio, digits=3))
println("  Transfer time:                ", round(T_mars / 86400, digits=1), " days")
println("  Transfer time:                ", round(T_mars / 86400 / 30, digits=1), " months")

# =============================================================================
# Example 3: Gravity Assist Trajectory
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 3: Venus Gravity Assist")
println("=" ^ 60)

println("""
Problem: Calculate a gravity assist at Venus with incoming velocity
of 5 km/s and periapsis altitude of 400 km.

Gravity assists use a planet's gravity to change spacecraft velocity
without expending fuel.
""")

response = solve("""
Calculate a gravity assist flyby at Venus with:
- Incoming hyperbolic excess velocity: 5 km/s
- Periapsis altitude: 400 km above Venus surface

Determine the turn angle and velocity change.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual calculation
println("\n--- Direct calculation ---")

v_inf = 5000.0  # m/s
R_venus = 6.0518e6  # m
mu_venus = 3.24859e14  # m³/s²
rp = R_venus + 400e3  # m

# Turn angle from hyperbolic geometry
delta = 2 * asin(1 / (1 + rp * v_inf^2 / mu_venus))

println("Venus Gravity Assist:")
println("  Turn angle: ", round(rad2deg(delta), digits=2), "°")
println("  Velocity change (max): ", round(2 * v_inf * sin(delta/2) / 1000, digits=3), " km/s")
println("  Periapsis velocity: ", round(sqrt(v_inf^2 + 2*mu_venus/rp) / 1000, digits=2), " km/s")

# =============================================================================
# Example 4: Delta-V Budget for a Mars Mission
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 4: Mars Mission Delta-V Budget")
println("=" ^ 60)

println("""
Problem: Create a complete delta-v budget for a Mars sample return mission.

Mission phases:
1. Earth departure (LEO to trans-Mars injection)
2. Mars orbit insertion
3. Mars surface descent
4. Mars surface ascent
5. Mars departure
6. Earth orbit insertion
""")

response = solve("""
Create a delta-v budget for a Mars sample return mission with:
1. Departure from 400 km LEO
2. Mars orbit insertion into 400 km circular orbit
3. Landing on Mars surface
4. Ascent to Mars orbit
5. Return to Earth
6. Earth orbit capture

Include 15% margins for each maneuver.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Reference values from literature
println("\n--- Reference values ---")
println("Typical Mars Mission Δv Budget:")
println("  Trans-Mars injection:    ~3.6 km/s")
println("  Mars orbit insertion:    ~2.1 km/s")
println("  Mars descent:            ~0.6 km/s (with aerobraking)")
println("  Mars ascent:             ~4.1 km/s")
println("  Trans-Earth injection:   ~2.4 km/s")
println("  Earth orbit insertion:   ~3.2 km/s")
println("  Total (one-way):         ~5.7 km/s")
println("  Total (round-trip):      ~16.0 km/s")

# =============================================================================
# Example 5: Rocket Staging Optimization
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 5: Two-Stage Rocket Optimization")
println("=" ^ 60)

println("""
Problem: Design a two-stage rocket to deliver 1000 kg payload to LEO.

Requirements:
- Total Δv: 9.5 km/s (includes gravity and drag losses)
- Stage 1 Isp: 300 s (kerosene/LOX)
- Stage 2 Isp: 350 s (hydrogen/LOX)
- Structural mass fraction: 10% per stage
""")

response = solve("""
Design a two-stage rocket to deliver 1000 kg payload to LEO with:
- Total delta-v requirement: 9500 m/s
- Stage 1: Isp = 300 s, structural fraction = 0.10
- Stage 2: Isp = 350 s, structural fraction = 0.10

Optimize the staging for minimum total mass.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Simple staging calculation
println("\n--- Verification calculation ---")

g0 = 9.80665  # m/s²
dv_total = 9500.0  # m/s
m_payload = 1000.0  # kg

# For optimal staging with same structural ratio: equal Δv per stage
dv_per_stage = dv_total / 2

# Stage 2
isp2 = 350.0
ve2 = isp2 * g0
eps2 = 0.10
mr2 = exp(dv_per_stage / ve2)
# m0_2 = m_payload * mr2, but accounting for structure...

println("Simplified calculation:")
println("  Δv per stage: ", round(dv_per_stage / 1000, digits=2), " km/s")
println("  Stage 2 mass ratio: ", round(mr2, digits=3))
println("  Stage 1 mass ratio: ", round(exp(dv_per_stage / (300*g0)), digits=3))

# =============================================================================
# Example 6: Lambert Problem - Direct Transfer
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 6: Lambert Problem Solver")
println("=" ^ 60)

println("""
Problem: Given two position vectors and a time of flight, find the
required velocities for an orbit connecting them.

This is the fundamental problem of orbit determination and mission design.
""")

response = solve("""
Solve Lambert's problem for:
- Initial position: [1.0, 0.0, 0.0] AU (at x-axis)
- Final position: [0.0, 1.5, 0.1] AU (off y-axis)
- Time of flight: 200 days
- Use Sun's gravitational parameter

Find the departure and arrival velocities.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# =============================================================================
# Example 7: Multi-Turn Conversation for Mission Design
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 7: Interactive Mission Design Session")
println("=" ^ 60)

println("""
This example demonstrates the multi-turn conversation capability
for iterative mission design.
""")

# Create a stateful agent
agent = Agent()

println("Turn 1: Initial query")
response1 = agent("What's the minimum delta-v to reach Mars from Earth?")
println("Response: ", response1.explanation.summary)

println("\nTurn 2: Follow-up question")
response2 = agent("What if we use a Venus gravity assist?")
println("Response: ", response2.explanation.summary)

println("\nTurn 3: Refinement")
response3 = agent("Calculate the launch window for this trajectory in 2026")
println("Response: ", response3.explanation.summary)

# =============================================================================
# Example 8: Low Earth Orbit Parameters
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 8: Orbital Period and Velocity Calculations")
println("=" ^ 60)

println("""
Problem: Calculate orbital parameters for the International Space Station
at approximately 420 km altitude.
""")

response = solve("""
Calculate the orbital parameters for a spacecraft in circular orbit
at 420 km altitude above Earth:
- Orbital velocity
- Orbital period
- Angular velocity
- Ground track repeat pattern
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)

# Verification
h = 420e3  # altitude in meters
R = 6.371e6  # Earth radius
r = R + h
mu = 3.986e14

v = sqrt(mu / r)
T = 2 * pi * sqrt(r^3 / mu)

println("\n--- Verification ---")
println("  Orbital radius:   ", round(r / 1e6, digits=3), " Mm")
println("  Orbital velocity: ", round(v / 1e3, digits=3), " km/s")
println("  Orbital period:   ", round(T / 60, digits=2), " minutes")
println("  Revolutions/day:  ", round(86400 / T, digits=2))

# =============================================================================
# Summary
# =============================================================================

println("\n" * "=" ^ 60)
println("SUMMARY")
println("=" ^ 60)

println("""
These examples demonstrated the trajectory design capabilities:

1. Hohmann Transfer (LEO → GEO)
   - Two-impulse minimum energy transfer
   - ~3.9 km/s total Δv

2. Interplanetary Transfer (Earth → Mars)
   - ~5.6 km/s total Δv
   - ~259 day transfer time

3. Gravity Assist
   - Velocity change without propellant
   - Turn angle depends on periapsis distance

4. Mission Δv Budget
   - Systematic mission planning
   - Margin allocation

5. Rocket Staging
   - Mass ratio optimization
   - Multi-stage design

6. Lambert Problem
   - Arbitrary two-point transfers
   - Foundational astrodynamics

7. Multi-turn Conversations
   - Iterative refinement
   - Context preservation

8. Orbital Parameters
   - Circular orbit analysis
   - ISS example

The agentic engine autonomously:
- Selected appropriate tools
- Performed calculations
- Verified results
- Generated explanations
""")

println("\nExamples completed successfully!")
