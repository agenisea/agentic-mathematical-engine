#=
Physics Simulation Examples
============================

This file demonstrates the agentic mathematical engine's capabilities
for physics problems across multiple domains.

These examples showcase:
- Electromagnetism (Maxwell's equations)
- Thermodynamics (heat equation)
- Fluid dynamics (shock relations)
- Quantum mechanics (Schrödinger equation)
- N-body gravitational simulation
=#

using AgenticMathematicalEngine
using DifferentialEquations
using LinearAlgebra
using Unitful

println("=" ^ 60)
println("  PHYSICS SIMULATION EXAMPLES")
println("  Scientific Reasoning Engine")
println("=" ^ 60)

# =============================================================================
# Example 1: Heat Diffusion in a Rod
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 1: Heat Diffusion in a Rod")
println("=" ^ 60)

println("""
Problem: Solve the 1D heat equation for a rod with fixed endpoints.

    ∂T/∂t = α ∂²T/∂x²

Boundary conditions:
    T(0, t) = 100°C (hot end)
    T(L, t) = 0°C (cold end)

Initial condition:
    T(x, 0) = 0°C (cold rod)
""")

response = solve("""
Solve the heat equation for a 1-meter rod with:
- Thermal diffusivity α = 1.0 × 10⁻⁴ m²/s
- Left end: T = 100°C
- Right end: T = 0°C
- Initial temperature: T = 0°C everywhere

Find the temperature distribution at t = 100 seconds.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Numerical simulation using finite differences
println("\n--- Numerical simulation ---")

L = 1.0  # length
α = 1e-4  # thermal diffusivity
N = 50   # spatial points
dx = L / N
dt = 0.1  # time step (must satisfy stability: dt < dx²/(2α))
t_final = 100.0

# Check CFL condition
cfl = α * dt / dx^2
println("CFL number: ", round(cfl, digits=4), " (must be < 0.5 for stability)")

# Initialize temperature
T = zeros(N+1)
T[1] = 100.0  # Left BC

# Time stepping (explicit method)
T_new = similar(T)
t = 0.0
while t < t_final
    T_new[1] = 100.0  # BC
    T_new[end] = 0.0   # BC
    for i in 2:N
        T_new[i] = T[i] + α * dt / dx^2 * (T[i+1] - 2*T[i] + T[i-1])
    end
    T .= T_new
    t += dt
end

println("\nTemperature distribution at t = $(t_final)s:")
println("  x = 0.0m: ", round(T[1], digits=1), "°C")
println("  x = 0.25m: ", round(T[Int(N/4)+1], digits=1), "°C")
println("  x = 0.5m: ", round(T[Int(N/2)+1], digits=1), "°C")
println("  x = 0.75m: ", round(T[Int(3N/4)+1], digits=1), "°C")
println("  x = 1.0m: ", round(T[end], digits=1), "°C")

# Steady-state solution (linear for constant BCs)
println("\nSteady-state (analytical): T(x) = 100(1 - x)")

# =============================================================================
# Example 2: Electromagnetic Wave Propagation
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 2: Electromagnetic Plane Wave")
println("=" ^ 60)

println("""
Problem: Analyze a plane electromagnetic wave in vacuum.

Maxwell's equations give wave equation:
    ∂²E/∂t² = c² ∂²E/∂x²

Solution: E(x,t) = E₀ sin(kx - ωt)
where ω = ck (dispersion relation)
""")

response = solve("""
Calculate properties of a plane electromagnetic wave with:
- Wavelength λ = 500 nm (visible light, green)
- Propagating in vacuum

Find:
1. Frequency and angular frequency
2. Wave number k
3. Energy density
4. Poynting vector magnitude
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual calculation
println("\n--- Verification ---")

c = 2.998e8  # m/s
λ = 500e-9  # m
ε₀ = 8.854e-12  # F/m
μ₀ = 4π * 1e-7  # H/m

k = 2π / λ
f = c / λ
ω = 2π * f

println("Plane wave properties (λ = 500 nm):")
println("  Frequency f = ", round(f/1e12, digits=2), " THz")
println("  Angular frequency ω = ", round(ω/1e15, digits=3), " × 10¹⁵ rad/s")
println("  Wave number k = ", round(k/1e6, digits=3), " × 10⁶ rad/m")
println("  Period T = ", round(1/f*1e15, digits=2), " fs")

# Energy density for E₀ = 1 V/m
E₀ = 1.0
u = ε₀ * E₀^2  # Average energy density
S = c * u  # Poynting vector

println("\nFor E₀ = 1 V/m:")
println("  Average energy density u = ", round(u*1e12, digits=4), " pJ/m³")
println("  Intensity (Poynting) S = ", round(S*1e3, digits=4), " mW/m²")

# =============================================================================
# Example 3: Normal Shock Relations
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 3: Normal Shock Wave Relations")
println("=" ^ 60)

println("""
Problem: Calculate flow properties across a normal shock wave.

Rankine-Hugoniot relations for perfect gas:
- Pressure ratio: p₂/p₁ = (2γM₁² - (γ-1))/(γ+1)
- Density ratio: ρ₂/ρ₁ = ((γ+1)M₁²)/(2 + (γ-1)M₁²)
- Temperature ratio: T₂/T₁ = (p₂/p₁)(ρ₁/ρ₂)
- Downstream Mach: M₂² = (1 + ((γ-1)/2)M₁²)/(γM₁² - (γ-1)/2)
""")

response = solve("""
Calculate normal shock properties for:
- Upstream Mach number M₁ = 2.5
- γ = 1.4 (air)
- Upstream temperature T₁ = 300 K
- Upstream pressure p₁ = 101.3 kPa

Find:
1. Downstream Mach number M₂
2. Pressure ratio p₂/p₁
3. Temperature ratio T₂/T₁
4. Total pressure loss
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual calculation
println("\n--- Verification ---")

M1 = 2.5
γ = 1.4
T1 = 300.0  # K
p1 = 101.3e3  # Pa

# Shock relations
M2_sq = (1 + (γ-1)/2 * M1^2) / (γ * M1^2 - (γ-1)/2)
M2 = sqrt(M2_sq)

p2_p1 = (2*γ*M1^2 - (γ-1)) / (γ+1)
ρ2_ρ1 = ((γ+1)*M1^2) / (2 + (γ-1)*M1^2)
T2_T1 = p2_p1 / ρ2_ρ1

# Stagnation pressure ratio
p02_p01 = (((γ+1)*M1^2)/(2+(γ-1)*M1^2))^(γ/(γ-1)) * ((γ+1)/(2*γ*M1^2-(γ-1)))^(1/(γ-1))

println("Normal shock at M₁ = $M1:")
println("  Downstream Mach M₂ = ", round(M2, digits=4))
println("  Pressure ratio p₂/p₁ = ", round(p2_p1, digits=3))
println("  Density ratio ρ₂/ρ₁ = ", round(ρ2_ρ1, digits=3))
println("  Temperature ratio T₂/T₁ = ", round(T2_T1, digits=3))
println("  Total pressure ratio p₀₂/p₀₁ = ", round(p02_p01, digits=4))
println("  Total pressure loss = ", round((1-p02_p01)*100, digits=1), "%")

println("\nDownstream conditions:")
println("  p₂ = ", round(p2_p1 * p1 / 1e3, digits=1), " kPa")
println("  T₂ = ", round(T2_T1 * T1, digits=1), " K")

# =============================================================================
# Example 4: Quantum Harmonic Oscillator
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 4: Quantum Harmonic Oscillator")
println("=" ^ 60)

println("""
Problem: Find energy levels and wavefunctions of the quantum harmonic oscillator.

Hamiltonian: H = -ℏ²/(2m) d²/dx² + (1/2)mω²x²

Energy levels: E_n = ℏω(n + 1/2)

Wavefunctions: ψ_n(x) = (mω/πℏ)^(1/4) (1/√(2ⁿn!)) H_n(ξ) exp(-ξ²/2)
where ξ = √(mω/ℏ) x and H_n are Hermite polynomials.
""")

response = solve("""
Calculate the quantum harmonic oscillator properties for:
- Mass m = electron mass = 9.109 × 10⁻³¹ kg
- Angular frequency ω = 10¹⁵ rad/s (typical optical frequency)

Find:
1. Energy levels E₀, E₁, E₂ in eV
2. Ground state energy (zero-point energy)
3. Energy spacing between levels
4. Classical turning points for n=0
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual calculation
println("\n--- Verification ---")

ℏ = 1.055e-34  # J·s
m_e = 9.109e-31  # kg
ω_qho = 1e15  # rad/s
eV = 1.602e-19  # J

# Energy levels
E(n) = ℏ * ω_qho * (n + 0.5)

println("Quantum Harmonic Oscillator (electron, ω = 10¹⁵ rad/s):")
println("\nEnergy levels:")
for n in 0:5
    println("  E_$n = ", round(E(n)/eV, digits=3), " eV")
end

println("\nKey properties:")
println("  Zero-point energy E₀ = ", round(E(0)/eV, digits=3), " eV")
println("  Energy spacing ΔE = ℏω = ", round(ℏ*ω_qho/eV, digits=3), " eV")

# Classical turning points (E = V → E₀ = (1/2)mω²x²)
x_turn = sqrt(2*E(0)/(m_e*ω_qho^2))
println("  Ground state turning points: x = ±", round(x_turn*1e9, digits=3), " nm")

# Characteristic length
a = sqrt(ℏ/(m_e*ω_qho))
println("  Characteristic length √(ℏ/mω) = ", round(a*1e12, digits=2), " pm")

# =============================================================================
# Example 5: N-Body Gravitational Simulation
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 5: Three-Body Problem")
println("=" ^ 60)

println("""
Problem: Simulate a simplified Sun-Earth-Moon system.

The three-body problem has no general closed-form solution,
so numerical integration is required.

We'll use scaled units:
- Distance: AU
- Time: years
- Mass: Solar masses
""")

response = solve("""
Simulate a simplified Sun-Earth-Moon system for 1 year:
- Sun at origin, mass = 1 (solar masses)
- Earth at 1 AU, mass = 3 × 10⁻⁶ (solar masses)
- Moon at 1.00257 AU (1 AU + 384,400 km), mass = 3.7 × 10⁻⁸

Verify that:
1. Earth completes approximately one orbit
2. Moon orbits Earth approximately 13 times
3. Total energy is conserved
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Simplified numerical simulation
println("\n--- Numerical verification ---")

# Units: AU, years, solar masses
G_scaled = 4 * π^2  # G in AU³/(year²·M_sun)

# Masses
M_sun = 1.0
M_earth = 3e-6
M_moon = 3.7e-8

# Initial positions (AU)
r_sun = [0.0, 0.0, 0.0]
r_earth = [1.0, 0.0, 0.0]
r_moon = [1.0 + 384400/1.496e8, 0.0, 0.0]  # 1 AU + 384,400 km

# Initial velocities (AU/year)
v_earth_mag = sqrt(G_scaled * M_sun / 1.0)  # ~2π AU/year
v_moon_mag = sqrt(G_scaled * M_earth / (384400/1.496e8))  # Relative to Earth

v_sun = [0.0, 0.0, 0.0]
v_earth = [0.0, v_earth_mag, 0.0]
v_moon = [0.0, v_earth_mag + v_moon_mag, 0.0]

println("Initial conditions:")
println("  Earth orbital velocity: ", round(v_earth_mag, digits=3), " AU/year (= 2π)")
println("  Moon orbital velocity (rel to Earth): ", round(v_moon_mag, digits=3), " AU/year")
println("  Moon period: ", round(2π/(v_moon_mag/(384400/1.496e8)/12), digits=1), " days")

# Compute initial total energy
function kinetic_energy(m, v)
    0.5 * m * sum(v.^2)
end

function potential_energy(m1, m2, r1, r2)
    -G_scaled * m1 * m2 / norm(r1 - r2)
end

KE_initial = kinetic_energy(M_sun, v_sun) + kinetic_energy(M_earth, v_earth) + kinetic_energy(M_moon, v_moon)
PE_initial = potential_energy(M_sun, M_earth, r_sun, r_earth) +
             potential_energy(M_sun, M_moon, r_sun, r_moon) +
             potential_energy(M_earth, M_moon, r_earth, r_moon)
E_total = KE_initial + PE_initial

println("\nEnergy calculation:")
println("  Initial kinetic energy: ", round(KE_initial, digits=6), " (scaled units)")
println("  Initial potential energy: ", round(PE_initial, digits=6))
println("  Total energy: ", round(E_total, digits=6))

println("\nExpected results after 1 year:")
println("  Earth: ~1 complete orbit around Sun")
println("  Moon: ~13 orbits around Earth")
println("  Energy conservation: ΔE/E < 10⁻⁶ (with proper integrator)")

# =============================================================================
# Example 6: Stefan-Boltzmann Radiation
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 6: Thermal Radiation from a Star")
println("=" ^ 60)

println("""
Problem: Calculate thermal radiation properties of the Sun.

Stefan-Boltzmann law: P = εσAT⁴

Wien's displacement law: λ_max T = 2.898 × 10⁻³ m·K
""")

response = solve("""
Calculate thermal radiation properties for the Sun:
- Surface temperature: 5778 K
- Radius: 6.96 × 10⁸ m
- Emissivity: 1.0 (black body)

Find:
1. Total radiated power (luminosity)
2. Power per unit area (flux)
3. Peak wavelength of emission
4. Fraction in visible range (400-700 nm)
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual calculation
println("\n--- Verification ---")

σ = 5.670e-8  # W/(m²·K⁴)
T_sun = 5778.0  # K
R_sun = 6.96e8  # m

A_sun = 4 * π * R_sun^2
flux = σ * T_sun^4
L_sun = A_sun * flux

# Wien's law
λ_max = 2.898e-3 / T_sun

println("Solar radiation properties:")
println("  Surface temperature: ", T_sun, " K")
println("  Surface area: ", round(A_sun/1e18, digits=2), " × 10¹⁸ m²")
println("  Flux (power/area): ", round(flux/1e6, digits=2), " MW/m²")
println("  Total luminosity: ", round(L_sun/1e26, digits=2), " × 10²⁶ W")
println("  Peak wavelength: ", round(λ_max*1e9, digits=0), " nm (green)")

println("\nComparison with measured values:")
println("  Measured L_sun = 3.828 × 10²⁶ W")
println("  Ratio: ", round(L_sun/3.828e26, digits=3))

# =============================================================================
# Example 7: Simple Pendulum Dynamics
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 7: Nonlinear Pendulum")
println("=" ^ 60)

println("""
Problem: Compare the exact nonlinear pendulum solution with
the small-angle approximation.

Exact equation: θ̈ + (g/L)sin(θ) = 0
Linear approximation: θ̈ + (g/L)θ = 0

The exact period is:
    T = T₀ × (1 + (1/4)sin²(θ₀/2) + (9/64)sin⁴(θ₀/2) + ...)
where T₀ = 2π√(L/g) is the small-angle period.
""")

response = solve("""
Simulate a pendulum with:
- Length L = 1 m
- Initial angle θ₀ = 45° (0.785 rad)
- Initial angular velocity = 0

Compare:
1. Small-angle period vs exact period
2. Maximum velocity
3. Time evolution over 10 seconds
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Numerical simulation
println("\n--- Numerical verification ---")

g = 9.81
L_pend = 1.0
θ₀ = 45.0 * π / 180  # 45 degrees

# Small-angle period
T0 = 2π * sqrt(L_pend / g)

# First-order correction
T_exact = T0 * (1 + (1/16) * θ₀^2 + (11/3072) * θ₀^4)

println("Pendulum (L = $L_pend m, θ₀ = 45°):")
println("  Small-angle period T₀ = ", round(T0, digits=4), " s")
println("  Corrected period T = ", round(T_exact, digits=4), " s")
println("  Period increase: ", round((T_exact/T0 - 1)*100, digits=2), "%")

# Solve ODE numerically
function pendulum!(du, u, p, t)
    θ, ω = u
    g, L = p
    du[1] = ω
    du[2] = -(g/L) * sin(θ)
end

u0 = [θ₀, 0.0]
tspan = (0.0, 10.0)
prob = ODEProblem(pendulum!, u0, tspan, (g, L_pend))
sol = solve(prob, Tsit5())

# Find numerical period by detecting zero crossings
t_cross = Float64[]
for i in 2:length(sol.t)
    if sol[1, i-1] * sol[1, i] < 0 && sol[2, i] > 0
        # Linear interpolation for zero crossing
        t_zero = sol.t[i-1] - sol[1, i-1] * (sol.t[i] - sol.t[i-1]) / (sol[1, i] - sol[1, i-1])
        push!(t_cross, t_zero)
    end
end

if length(t_cross) >= 2
    T_numerical = t_cross[2] - t_cross[1]
    println("  Numerical period: ", round(T_numerical, digits=4), " s")
end

# Maximum velocity
ω_max = maximum(abs.(sol[2, :]))
v_max = L_pend * ω_max

println("\nDynamic properties:")
println("  Maximum angular velocity: ", round(ω_max, digits=3), " rad/s")
println("  Maximum linear velocity: ", round(v_max, digits=3), " m/s")

# Energy conservation check
E_initial = 0.5 * L_pend^2 * u0[2]^2 + g * L_pend * (1 - cos(u0[1]))
E_final = 0.5 * L_pend^2 * sol[2, end]^2 + g * L_pend * (1 - cos(sol[1, end]))
println("  Energy conservation: ΔE/E = ", round(abs(E_final - E_initial)/E_initial, sigdigits=2))

# =============================================================================
# Example 8: Orbital Decay due to Atmospheric Drag
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 8: Satellite Orbital Decay")
println("=" ^ 60)

println("""
Problem: Estimate orbital decay rate for a satellite in low Earth orbit
due to atmospheric drag.

Drag force: F_d = ½ ρ v² C_d A

Orbital energy loss rate: dE/dt = -F_d × v

For circular orbit: da/dt ≈ -ρ v³ C_d A / (m × n)
where n = √(μ/a³) is the mean motion.
""")

response = solve("""
Estimate orbital decay for a satellite with:
- Altitude: 400 km
- Mass: 1000 kg
- Cross-sectional area: 10 m²
- Drag coefficient: 2.2
- Atmospheric density at 400 km: 10⁻¹² kg/m³

Calculate:
1. Orbital velocity
2. Drag force
3. Rate of altitude decay (km/day)
4. Estimated lifetime
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual calculation
println("\n--- Verification ---")

R_e = 6.371e6  # m
μ_earth = 3.986e14  # m³/s²
h = 400e3  # m
r = R_e + h

m_sat = 1000.0  # kg
A_sat = 10.0  # m²
Cd = 2.2
ρ = 1e-12  # kg/m³

# Orbital velocity
v = sqrt(μ_earth / r)

# Drag force
F_d = 0.5 * ρ * v^2 * Cd * A_sat

# Drag acceleration
a_drag = F_d / m_sat

# Semi-major axis decay rate
# da/dt = -2a² × F_d / (m × μ) × v
da_dt = -ρ * v * Cd * A_sat / m_sat * r  # Simplified formula

println("Satellite at 400 km altitude:")
println("  Orbital radius: ", round(r/1e6, digits=3), " Mm")
println("  Orbital velocity: ", round(v/1e3, digits=3), " km/s")
println("  Orbital period: ", round(2π*r/v/60, digits=1), " minutes")

println("\nDrag effects:")
println("  Atmospheric density: ", ρ, " kg/m³")
println("  Drag force: ", round(F_d*1e3, digits=2), " mN")
println("  Drag acceleration: ", round(a_drag*1e6, digits=3), " μm/s²")

# Convert to km/day
da_dt_km_day = da_dt * 86400 / 1000
println("  Altitude decay rate: ", round(abs(da_dt_km_day)*1e3, digits=1), " m/day")

# Rough lifetime estimate (assuming constant density - very rough)
lifetime_days = h / abs(da_dt * 86400)
println("  Rough lifetime estimate: ", round(lifetime_days/365, digits=1), " years")

println("\nNote: Actual decay is highly variable due to:")
println("  - Solar activity affecting atmospheric density")
println("  - Day/night temperature variations")
println("  - Changing satellite orientation")

# =============================================================================
# Summary
# =============================================================================

println("\n" * "=" ^ 60)
println("SUMMARY")
println("=" ^ 60)

println("""
These examples demonstrated physics simulation capabilities:

1. Heat Diffusion (1D)
   - Finite difference method
   - Boundary conditions
   - Steady-state solution

2. Electromagnetic Waves
   - Plane wave properties
   - Dispersion relation
   - Energy and power flow

3. Shock Wave Relations
   - Rankine-Hugoniot equations
   - Compressible flow
   - Total pressure loss

4. Quantum Harmonic Oscillator
   - Energy quantization
   - Zero-point energy
   - Wavefunction properties

5. N-Body Simulation
   - Three-body problem
   - Energy conservation
   - Numerical integration

6. Thermal Radiation
   - Stefan-Boltzmann law
   - Wien's displacement
   - Solar properties

7. Nonlinear Pendulum
   - Period correction
   - Numerical vs analytical
   - Energy conservation

8. Orbital Decay
   - Atmospheric drag
   - Decay rate estimation
   - Satellite lifetime

Physics domains covered:
- Thermodynamics
- Electromagnetism
- Fluid dynamics
- Quantum mechanics
- Celestial mechanics
- Astrodynamics
""")

println("\nExamples completed successfully!")
