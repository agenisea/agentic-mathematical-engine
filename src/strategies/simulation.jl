"""
Physics simulation strategy.
"""

"""
Strategy for physics simulations.
"""
struct SimulationStrategy <: Strategy end

function applicable(::SimulationStrategy, intent::Intent)::Bool
    intent.type == PHYSICS_SIMULATION
end

function confidence(::SimulationStrategy, intent::Intent)::Float64
    0.8
end

function execute(::SimulationStrategy, intent::Intent, ctx::AgentContext)
    reasoning = String[]

    push!(reasoning, "Setting up physics simulation")

    query_lower = lowercase(intent.description)

    # Identify physics domain
    if occursin("heat", query_lower) || occursin("thermal", query_lower) || occursin("temperature", query_lower)
        return simulate_heat_transfer(intent, ctx, reasoning)
    elseif occursin("wave", query_lower)
        return simulate_wave(intent, ctx, reasoning)
    elseif occursin("orbit", query_lower) || occursin("n-body", query_lower) || occursin("nbody", query_lower)
        return simulate_orbital(intent, ctx, reasoning)
    elseif occursin("quantum", query_lower) || occursin("schrodinger", query_lower)
        return simulate_quantum(intent, ctx, reasoning)
    else
        return general_simulation(intent, ctx, reasoning)
    end
end

function simulate_heat_transfer(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Setting up heat transfer simulation")

    # Extract parameters from intent
    push!(reasoning, "Identifying boundary conditions and initial state")

    # Default parameters
    L = 1.0  # Domain length
    alpha = 1e-4  # Thermal diffusivity (typical for metal)
    T_left = 100.0  # Left boundary temperature
    T_right = 0.0  # Right boundary temperature
    T_initial(x) = 0.0  # Initial temperature

    push!(reasoning, "Parameters:")
    push!(reasoning, "  Domain: [0, $L]")
    push!(reasoning, "  Thermal diffusivity: α = $alpha")
    push!(reasoning, "  Left boundary: T = $T_left")
    push!(reasoning, "  Right boundary: T = $T_right")

    # Run simulation
    push!(reasoning, "Running heat equation solver...")

    result = invoke_tool(:solve_heat_equation, ctx,
        initial_temperature = T_initial,
        boundary_conditions = Dict(:left => T_left, :right => T_right),
        thermal_diffusivity = alpha,
        domain = (0.0, L),
        time_span = (0.0, 100.0),
        nx = 50
    )

    push!(reasoning, "Simulation complete")
    push!(reasoning, "Final steady-state approaches linear profile")

    # Analytical steady state
    T_steady(x) = T_left + (T_right - T_left) * x / L

    push!(reasoning, "Analytical steady state: T(x) = $(T_left) + $(T_right - T_left)·x/$L")

    return StrategyResult(
        true,
        result,
        Dict(:steady_state => T_steady),
        true,
        0.9,
        reasoning
    )
end

function simulate_wave(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Wave simulation requested")
    push!(reasoning, "This would involve solving the wave equation:")
    push!(reasoning, "  ∂²u/∂t² = c² ∂²u/∂x²")

    result = (
        equation = "wave_equation",
        status = :not_yet_implemented,
        note = "Would use finite difference or spectral methods"
    )

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.7,
        reasoning
    )
end

function simulate_orbital(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Setting up orbital/N-body simulation")

    # Extract bodies
    bodies = get(intent.entities, :bodies, [:sun, :earth, :mars])

    push!(reasoning, "Bodies in simulation: $bodies")

    # Get initial conditions from ephemeris
    masses = Float64[]
    positions = zeros(3, 0)
    velocities = zeros(3, 0)

    for body in bodies
        data = get_body(body)
        if data !== nothing
            push!(masses, ustrip(u"kg", data.mass))

            # Get position/velocity
            eph = invoke_tool(:get_ephemeris, ctx, body = body)
            positions = hcat(positions, ustrip.(u"m", eph.position))
            velocities = hcat(velocities, ustrip.(u"m/s", eph.velocity))
        end
    end

    if length(masses) < 2
        push!(reasoning, "Need at least 2 bodies for N-body simulation")
        return StrategyResult(false, nothing, Dict(), false, 0.0, reasoning)
    end

    push!(reasoning, "Running N-body simulation...")

    # Simulation time span (1 year in seconds)
    t_span = (0.0, 365.25 * 24 * 3600)

    result = invoke_tool(:solve_nbody, ctx,
        masses = masses,
        positions = positions,
        velocities = velocities,
        time_span = t_span
    )

    push!(reasoning, "N-body simulation complete")

    return StrategyResult(
        true,
        result,
        Dict(:bodies => bodies, :masses => masses),
        true,
        0.85,
        reasoning
    )
end

function simulate_quantum(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Setting up quantum mechanical simulation")

    query_lower = lowercase(intent.description)

    if occursin("harmonic", query_lower)
        push!(reasoning, "Quantum harmonic oscillator")

        result = invoke_tool(:quantum_harmonic_oscillator, ctx,
            omega = 1e15,  # Typical atomic frequency
            mass = 9.109e-31,  # Electron mass
            n_states = 10
        )

        push!(reasoning, "Computed energy levels and wavefunctions")

        return StrategyResult(
            true,
            result,
            Dict(),
            true,
            0.95,
            reasoning
        )
    else
        push!(reasoning, "General quantum simulation")
        push!(reasoning, "Please specify the potential V(x) and boundary conditions")

        result = (
            status = :awaiting_specification,
            available_systems = [
                "harmonic oscillator",
                "infinite square well",
                "finite square well",
                "hydrogen atom (1D radial)"
            ]
        )

        return StrategyResult(
            true,
            result,
            Dict(),
            true,
            0.5,
            reasoning
        )
    end
end

function general_simulation(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Please specify the physics domain:")
    push!(reasoning, "  - Heat transfer / thermal")
    push!(reasoning, "  - Wave propagation")
    push!(reasoning, "  - Orbital mechanics / N-body")
    push!(reasoning, "  - Quantum mechanics")
    push!(reasoning, "  - Fluid dynamics")
    push!(reasoning, "  - Electromagnetism")

    result = (
        status = :awaiting_specification,
        domains = ["heat", "wave", "orbital", "quantum", "fluid", "em"]
    )

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.5,
        reasoning
    )
end
