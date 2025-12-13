#=
Stability Analysis Examples
============================

This file demonstrates the agentic mathematical engine's capabilities
for analyzing dynamical systems stability.

These examples showcase:
- Linear stability analysis via eigenvalues
- Lyapunov stability concepts
- Phase space analysis
- Lagrange point stability
- Control system stability
=#

using AgenticMathematicalEngine
using LinearAlgebra

println("=" ^ 60)
println("  STABILITY ANALYSIS EXAMPLES")
println("  Scientific Reasoning Engine")
println("=" ^ 60)

# =============================================================================
# Example 1: Simple Harmonic Oscillator
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 1: Simple Harmonic Oscillator")
println("=" ^ 60)

println("""
Problem: Analyze the stability of a simple harmonic oscillator.

The system:  ẍ + ω²x = 0

State space form:
    ẋ = v
    v̇ = -ω²x

The eigenvalues of the Jacobian determine stability.
""")

response = solve("""
Analyze the stability of a simple harmonic oscillator with natural frequency ω = 2 rad/s.

The system is:
- dx/dt = v
- dv/dt = -ω²x

Find the equilibrium point, compute the Jacobian, and determine stability
from the eigenvalues.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Verification ---")

ω = 2.0
A = [0.0 1.0; -ω^2 0.0]  # Jacobian at equilibrium (0,0)
eigenvalues = eigvals(A)

println("Jacobian matrix A:")
display(A)
println("\nEigenvalues: ", eigenvalues)
println("Real parts: ", real.(eigenvalues))
println("\nInterpretation:")
println("  Eigenvalues are purely imaginary (±2i)")
println("  This indicates a CENTER (marginally stable)")
println("  Trajectories are periodic orbits around the equilibrium")

# =============================================================================
# Example 2: Damped Harmonic Oscillator
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 2: Damped Harmonic Oscillator")
println("=" ^ 60)

println("""
Problem: Analyze stability for damped oscillator: ẍ + 2ζωₙẋ + ωₙ²x = 0

Three regimes:
- Underdamped (ζ < 1): oscillatory decay
- Critically damped (ζ = 1): fastest non-oscillatory decay
- Overdamped (ζ > 1): slow exponential decay
""")

response = solve("""
Analyze the stability of a damped harmonic oscillator with:
- Natural frequency ωₙ = 5 rad/s
- Damping ratio ζ = 0.3 (underdamped)

System:
- dx/dt = v
- dv/dt = -2ζωₙv - ωₙ²x

Determine:
1. Eigenvalues
2. Stability type
3. Damped natural frequency
4. Time constant
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Verification ---")

ωn = 5.0
ζ = 0.3

A_damped = [0.0 1.0; -ωn^2 -2*ζ*ωn]
eigenvalues_damped = eigvals(A_damped)

# Analytical eigenvalues
λ_analytical = -ζ*ωn .+ [1, -1] .* ωn * sqrt(Complex(ζ^2 - 1))

println("System parameters:")
println("  ωₙ = ", ωn, " rad/s")
println("  ζ = ", ζ)

println("\nJacobian matrix A:")
display(A_damped)

println("\nEigenvalues: ", eigenvalues_damped)
println("Analytical: λ = -ζωₙ ± ωₙ√(ζ²-1)")
println("          = ", λ_analytical)

println("\nDerived quantities:")
println("  Real part: ", real(eigenvalues_damped[1]), " (decay rate)")
println("  Damped frequency ωd = ωₙ√(1-ζ²) = ", ωn * sqrt(1 - ζ^2), " rad/s")
println("  Time constant τ = 1/(ζωₙ) = ", 1/(ζ*ωn), " s")

println("\nStability: ASYMPTOTICALLY STABLE")
println("  (All eigenvalues have negative real parts)")

# =============================================================================
# Example 3: Inverted Pendulum
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 3: Inverted Pendulum (Unstable System)")
println("=" ^ 60)

println("""
Problem: Analyze stability of an inverted pendulum.

Linearized about the upright position (θ = π):
    θ̈ = (g/L)θ

where θ is the deviation from upright.

This is an unstable equilibrium!
""")

response = solve("""
Analyze the stability of an inverted pendulum linearized about the upright position.

System (after linearization about θ = π):
- dθ/dt = ω
- dω/dt = (g/L)θ

Parameters:
- g = 9.81 m/s²
- L = 1.0 m

Determine if the upright position is stable.
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Verification ---")

g = 9.81
L = 1.0

A_pendulum = [0.0 1.0; g/L 0.0]
eigenvalues_pendulum = eigvals(A_pendulum)

println("Jacobian matrix A:")
display(A_pendulum)

println("\nEigenvalues: ", eigenvalues_pendulum)
println("  λ₁ = +", sqrt(g/L), " (positive real → unstable)")
println("  λ₂ = -", sqrt(g/L), " (negative real → stable direction)")

println("\nStability: UNSTABLE (SADDLE POINT)")
println("  One positive eigenvalue → exponential growth")
println("  System has stable and unstable manifolds")

# =============================================================================
# Example 4: Coupled Oscillators
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 4: Coupled Oscillators (Normal Modes)")
println("=" ^ 60)

println("""
Problem: Find normal modes of two coupled oscillators.

    m₁ẍ₁ = -k₁x₁ - k₁₂(x₁ - x₂)
    m₂ẍ₂ = -k₂x₂ - k₁₂(x₂ - x₁)

The eigenvalues give the normal mode frequencies.
""")

response = solve("""
Analyze two coupled harmonic oscillators with:
- m₁ = m₂ = 1 kg
- k₁ = k₂ = 10 N/m (individual spring constants)
- k₁₂ = 2 N/m (coupling spring)

Find:
1. The normal mode frequencies
2. The normal mode shapes (eigenvectors)
3. Stability of the equilibrium
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Verification ---")

m1, m2 = 1.0, 1.0
k1, k2, k12 = 10.0, 10.0, 2.0

# State: [x1, x2, v1, v2]
# The A matrix for coupled system
A_coupled = [
    0.0 0.0 1.0 0.0;
    0.0 0.0 0.0 1.0;
    -(k1+k12)/m1 k12/m1 0.0 0.0;
    k12/m2 -(k2+k12)/m2 0.0 0.0
]

eigenvalues_coupled = eigvals(A_coupled)
eigenvectors_coupled = eigvecs(A_coupled)

println("System matrix A (4×4):")
display(round.(A_coupled, digits=2))

println("\nEigenvalues: ")
for (i, λ) in enumerate(eigenvalues_coupled)
    println("  λ$i = ", λ)
end

# Normal mode frequencies
println("\nNormal mode frequencies:")
freqs = abs.(imag.(eigenvalues_coupled[1:2:end]))
println("  ω₁ = ", freqs[1], " rad/s (in-phase mode)")
println("  ω₂ = ", freqs[2], " rad/s (anti-phase mode)")

println("\nAnalytical frequencies:")
println("  ω₁ = √(k/m) = √(", k1, "/", m1, ") = ", sqrt(k1/m1), " rad/s")
println("  ω₂ = √((k+2k₁₂)/m) = √(", k1+2*k12, "/", m1, ") = ", sqrt((k1+2*k12)/m1), " rad/s")

println("\nStability: CENTER (marginally stable)")
println("  All eigenvalues are purely imaginary")

# =============================================================================
# Example 5: Lagrange Point L4 Stability
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 5: Lagrange Point L4 Stability")
println("=" ^ 60)

println("""
Problem: Analyze stability of the L4 Lagrange point in the
circular restricted three-body problem (CR3BP).

The L4 point forms an equilateral triangle with the two massive bodies.
Stability depends on the mass ratio μ = m₂/(m₁+m₂).
""")

response = solve("""
Analyze the stability of the L4 Lagrange point for the Sun-Earth system.

Given:
- Mass ratio μ = M_Earth/(M_Sun + M_Earth) ≈ 3.003 × 10⁻⁶
- Critical mass ratio μ_crit = 0.0385 (Routh criterion)

Questions:
1. Is L4 stable for the Sun-Earth system?
2. What are the eigenvalues?
3. What is the physical meaning of the eigenmodes?
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Verification ---")

μ = 3.003e-6  # Mass ratio for Sun-Earth system
μ_crit = 0.0385  # Routh criterion

println("Sun-Earth System L4 Analysis:")
println("  Mass ratio μ = ", μ)
println("  Critical ratio μ_crit = ", μ_crit)
println("  μ < μ_crit? ", μ < μ_crit, " → STABLE")

# Linearized CR3BP at L4
# Position of L4: (1/2 - μ, √3/2, 0) in rotating frame
# The Jacobian eigenvalues for small μ are approximately:
# λ = ±i * (1 ± √(1 - 27μ(1-μ))^(1/2)) / 2

# For very small μ:
# λ₁,₂ ≈ ±i * 1 (fast frequency, ~1 year)
# λ₃,₄ ≈ ±i * √(27μ/4) (slow frequency)

slow_freq = sqrt(27 * μ / 4)
println("\nApproximate eigenvalues:")
println("  λ₁,₂ ≈ ±i (fast mode, period ≈ 1 year)")
println("  λ₃,₄ ≈ ±", slow_freq, "i (slow mode, period ≈ ", 2π/slow_freq, " years)")

println("\nPhysical interpretation:")
println("  Objects near L4 undergo quasi-periodic 'tadpole' orbits")
println("  Short-period: yearly oscillation")
println("  Long-period: libration over ~200 years")

println("\nReal-world confirmation:")
println("  Trojan asteroids exist at Jupiter's L4/L5 (thousands known)")
println("  Earth Trojans also discovered (e.g., 2010 TK7)")

# =============================================================================
# Example 6: Control System Stability - PID Controller
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 6: PID Controller Stability Analysis")
println("=" ^ 60)

println("""
Problem: Analyze closed-loop stability of a second-order plant
with PID control.

Plant: G(s) = 1/(s² + 2s + 3)
Controller: C(s) = Kp + Ki/s + Kd*s

Closed-loop: T(s) = C(s)G(s)/(1 + C(s)G(s))
""")

response = solve("""
Analyze the stability of a second-order system with PID control.

Plant transfer function: G(s) = 1/(s² + 2s + 3)

PID gains:
- Kp = 10
- Ki = 5
- Kd = 2

Determine:
1. Closed-loop characteristic polynomial
2. Pole locations
3. Stability (all poles in left half-plane?)
4. Damping and natural frequency
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification using state-space representation
println("\n--- Verification ---")

Kp, Ki, Kd = 10.0, 5.0, 2.0

# Closed-loop characteristic polynomial:
# s³ + (2 + Kd)s² + (3 + Kp)s + Ki = 0
# = s³ + 4s² + 13s + 5 = 0

# Companion matrix for polynomial analysis
char_poly = [4.0, 13.0, 5.0]  # coefficients of s², s¹, s⁰
companion = [
    -char_poly[1] -char_poly[2] -char_poly[3];
    1.0 0.0 0.0;
    0.0 1.0 0.0
]

poles = eigvals(companion)

println("Closed-loop characteristic polynomial:")
println("  s³ + $(2+Kd)s² + $(3+Kp)s + $Ki = 0")

println("\nClosed-loop poles:")
for (i, p) in enumerate(poles)
    println("  p$i = ", p)
end

println("\nStability check:")
println("  All poles have Re(p) < 0? ", all(real.(poles) .< 0))
if all(real.(poles) .< 0)
    println("  → System is STABLE")
else
    println("  → System is UNSTABLE")
end

# =============================================================================
# Example 7: Nonlinear System - Van der Pol Oscillator
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 7: Van der Pol Oscillator")
println("=" ^ 60)

println("""
Problem: Analyze the Van der Pol oscillator, a classic nonlinear system.

    ẍ - μ(1 - x²)ẋ + x = 0

For μ > 0:
- The origin is an unstable equilibrium
- There exists a stable limit cycle
""")

response = solve("""
Analyze the Van der Pol oscillator with μ = 1.0:

System:
- dx/dt = y
- dy/dt = μ(1 - x²)y - x

Questions:
1. What are the equilibrium points?
2. Linearize about the origin and find eigenvalues
3. Is the origin stable or unstable?
4. What is the long-term behavior of the system?
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Verification ---")

μ_vdp = 1.0

# Jacobian at origin (x=0, y=0)
# ∂f₁/∂x = 0,  ∂f₁/∂y = 1
# ∂f₂/∂x = -2μxy - 1 = -1 (at origin)
# ∂f₂/∂y = μ(1-x²) = μ (at origin)

J_origin = [0.0 1.0; -1.0 μ_vdp]
eigenvalues_vdp = eigvals(J_origin)

println("Van der Pol oscillator (μ = $μ_vdp)")
println("\nEquilibrium: (x, y) = (0, 0)")

println("\nJacobian at origin:")
display(J_origin)

println("\nEigenvalues: ", eigenvalues_vdp)
println("  Real parts: ", real.(eigenvalues_vdp))

println("\nStability at origin: UNSTABLE FOCUS")
println("  (Complex eigenvalues with positive real part)")

println("\nLong-term behavior:")
println("  The system has a stable LIMIT CYCLE")
println("  All trajectories (except origin) approach this periodic orbit")
println("  Limit cycle amplitude ≈ 2 for μ = 1")

# =============================================================================
# Example 8: Matrix Stability Criteria
# =============================================================================

println("\n" * "=" ^ 60)
println("Example 8: Various Matrix Stability Tests")
println("=" ^ 60)

println("""
Problem: Apply multiple stability criteria to a system matrix.

We'll check:
1. Eigenvalue criterion (all Re(λ) < 0)
2. Routh-Hurwitz criterion
3. Lyapunov equation (P > 0 exists such that A'P + PA < 0)
""")

response = solve("""
Determine stability of the system ẋ = Ax where:

A = [-2  1  0]
    [ 1 -3  1]
    [ 0  1 -2]

Use:
1. Direct eigenvalue computation
2. Characteristic polynomial analysis
3. Verify the system is stable
""")

println("Agent Response:")
println("-" ^ 40)
println("Result: ", response.result)
println("Confidence: ", round(response.confidence * 100, digits=1), "%")

# Manual verification
println("\n--- Verification ---")

A_test = [-2.0 1.0 0.0; 1.0 -3.0 1.0; 0.0 1.0 -2.0]

println("System matrix A:")
display(A_test)

eigenvalues_test = eigvals(A_test)
println("\nEigenvalues:")
for (i, λ) in enumerate(eigenvalues_test)
    println("  λ$i = ", λ)
end

println("\nStability tests:")
println("  1. All Re(λ) < 0? ", all(real.(eigenvalues_test) .< 0))
println("  2. Trace(A) < 0? ", tr(A_test), " < 0 → ", tr(A_test) < 0)
println("  3. det(A) ≠ 0? ", det(A_test), " ≠ 0 → ", det(A_test) != 0)

# Lyapunov stability: solve A'P + PA = -Q for P
Q = Matrix{Float64}(I, 3, 3)
P = lyap(A_test, Q)

println("\nLyapunov test (A'P + PA = -I):")
println("  P matrix:")
display(round.(P, digits=4))
println("  P positive definite? ", all(eigvals(P) .> 0))

if all(real.(eigenvalues_test) .< 0)
    println("\n→ System is ASYMPTOTICALLY STABLE")
end

# =============================================================================
# Summary
# =============================================================================

println("\n" * "=" ^ 60)
println("SUMMARY")
println("=" ^ 60)

println("""
These examples demonstrated stability analysis capabilities:

1. Simple Harmonic Oscillator
   - Center equilibrium (purely imaginary eigenvalues)
   - Marginally stable (periodic orbits)

2. Damped Harmonic Oscillator
   - Asymptotically stable (negative real parts)
   - Damping ratio determines behavior type

3. Inverted Pendulum
   - Saddle point (one positive eigenvalue)
   - Unstable equilibrium

4. Coupled Oscillators
   - Normal mode analysis via eigenvalues
   - Mode shapes from eigenvectors

5. Lagrange Point L4
   - Conditional stability (depends on mass ratio)
   - Quasi-periodic orbits for stable case

6. PID Control System
   - Closed-loop pole placement
   - Stability margin analysis

7. Van der Pol Oscillator
   - Nonlinear system analysis
   - Limit cycles and bifurcations

8. General Matrix Stability
   - Multiple stability criteria
   - Lyapunov equation approach

Key stability concepts:
- Asymptotically stable: All Re(λ) < 0
- Marginally stable: Re(λ) ≤ 0, with Re(λ) = 0 being simple
- Unstable: Any Re(λ) > 0
""")

println("\nExamples completed successfully!")
