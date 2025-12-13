"""
Mathematical derivation strategy.
"""

"""
Strategy for mathematical derivations.
"""
struct DerivationStrategy <: Strategy end

function applicable(::DerivationStrategy, intent::Intent)::Bool
    intent.type == DERIVATION
end

function confidence(::DerivationStrategy, intent::Intent)::Float64
    0.8
end

function execute(::DerivationStrategy, intent::Intent, ctx::AgentContext)
    reasoning = String[]

    push!(reasoning, "Beginning mathematical derivation")

    query_lower = lowercase(intent.description)

    # Identify derivation type
    if occursin("rocket", query_lower) || occursin("tsiolkovsky", query_lower)
        return derive_rocket_equation(intent, ctx, reasoning)
    elseif occursin("vis-viva", query_lower) || occursin("vis viva", query_lower)
        return derive_vis_viva(intent, ctx, reasoning)
    elseif occursin("kepler", query_lower)
        return derive_keplers_laws(intent, ctx, reasoning)
    else
        return general_derivation(intent, ctx, reasoning)
    end
end

function derive_rocket_equation(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Deriving the Tsiolkovsky rocket equation")

    push!(reasoning, "")
    push!(reasoning, "Starting from conservation of momentum:")
    push!(reasoning, "  (m + dm)(v + dv) + (-dm)(v - v_e) = mv")
    push!(reasoning, "")
    push!(reasoning, "Where:")
    push!(reasoning, "  m = rocket mass")
    push!(reasoning, "  v = rocket velocity")
    push!(reasoning, "  v_e = exhaust velocity (relative to rocket)")
    push!(reasoning, "  dm = mass expelled (negative)")
    push!(reasoning, "")
    push!(reasoning, "Expanding:")
    push!(reasoning, "  mv + m·dv + dm·v + dm·dv - dm·v + dm·v_e = mv")
    push!(reasoning, "")
    push!(reasoning, "Simplifying (neglecting dm·dv as second-order small):")
    push!(reasoning, "  m·dv = -dm·v_e")
    push!(reasoning, "")
    push!(reasoning, "Integrating from initial mass m₀ to final mass m_f:")
    push!(reasoning, "  ∫dv = -v_e ∫(dm/m)")
    push!(reasoning, "")
    push!(reasoning, "  Δv = v_e · ln(m₀/m_f)")
    push!(reasoning, "")
    push!(reasoning, "Using v_e = I_sp · g₀:")
    push!(reasoning, "  Δv = I_sp · g₀ · ln(m₀/m_f)")
    push!(reasoning, "")
    push!(reasoning, "This is the Tsiolkovsky rocket equation. ∎")

    result = (
        derivation = :rocket_equation,
        final_form = "Δv = I_sp · g₀ · ln(m₀/m_f)",
        alternative_form = "m_f/m₀ = exp(-Δv/(I_sp·g₀))",
        assumptions = [
            "No external forces",
            "Constant exhaust velocity",
            "Instantaneous mass ejection"
        ]
    )

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.99,
        reasoning
    )
end

function derive_vis_viva(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Deriving the vis-viva equation")

    push!(reasoning, "")
    push!(reasoning, "Starting from conservation of energy:")
    push!(reasoning, "  E = (1/2)mv² - GMm/r = constant")
    push!(reasoning, "")
    push!(reasoning, "Dividing by m (specific orbital energy):")
    push!(reasoning, "  ε = v²/2 - μ/r")
    push!(reasoning, "")
    push!(reasoning, "For an elliptical orbit:")
    push!(reasoning, "  - At periapsis: r = a(1-e), v = v_p")
    push!(reasoning, "  - At apoapsis: r = a(1+e), v = v_a")
    push!(reasoning, "")
    push!(reasoning, "Using angular momentum conservation: r·v_⊥ = h = constant")
    push!(reasoning, "  h² = μ·a(1-e²)")
    push!(reasoning, "")
    push!(reasoning, "At periapsis (v purely tangential):")
    push!(reasoning, "  ε = v_p²/2 - μ/(a(1-e))")
    push!(reasoning, "")
    push!(reasoning, "At apoapsis:")
    push!(reasoning, "  ε = v_a²/2 - μ/(a(1+e))")
    push!(reasoning, "")
    push!(reasoning, "The specific energy for an ellipse is:")
    push!(reasoning, "  ε = -μ/(2a)")
    push!(reasoning, "")
    push!(reasoning, "Therefore:")
    push!(reasoning, "  v²/2 - μ/r = -μ/(2a)")
    push!(reasoning, "")
    push!(reasoning, "Solving for v²:")
    push!(reasoning, "  v² = μ(2/r - 1/a)")
    push!(reasoning, "")
    push!(reasoning, "This is the vis-viva equation. ∎")

    result = (
        derivation = :vis_viva,
        final_form = "v² = μ(2/r - 1/a)",
        special_cases = Dict(
            :circular => "v = √(μ/r) when r = a",
            :escape => "v = √(2μ/r) when a → ∞",
            :parabolic => "v² = 2μ/r at any r"
        ),
        assumptions = [
            "Two-body problem",
            "Point masses",
            "No perturbations"
        ]
    )

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.99,
        reasoning
    )
end

function derive_keplers_laws(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Deriving Kepler's Third Law from Newton's laws")

    push!(reasoning, "")
    push!(reasoning, "For circular orbit, gravitational force provides centripetal force:")
    push!(reasoning, "  GMm/r² = mv²/r")
    push!(reasoning, "")
    push!(reasoning, "Simplifying:")
    push!(reasoning, "  v² = GM/r")
    push!(reasoning, "")
    push!(reasoning, "Orbital period T is circumference divided by velocity:")
    push!(reasoning, "  T = 2πr/v")
    push!(reasoning, "")
    push!(reasoning, "Substituting v = √(GM/r):")
    push!(reasoning, "  T = 2πr/√(GM/r) = 2π√(r³/GM)")
    push!(reasoning, "")
    push!(reasoning, "Squaring:")
    push!(reasoning, "  T² = 4π²r³/GM")
    push!(reasoning, "")
    push!(reasoning, "For elliptical orbits, r → a (semi-major axis):")
    push!(reasoning, "  T² = 4π²a³/GM")
    push!(reasoning, "")
    push!(reasoning, "Or equivalently:")
    push!(reasoning, "  T²/a³ = 4π²/GM = constant")
    push!(reasoning, "")
    push!(reasoning, "This is Kepler's Third Law. ∎")

    result = (
        derivation = :keplers_third_law,
        final_form = "T² = 4π²a³/(GM)",
        ratio_form = "T²/a³ = constant for all orbits around same body",
        notes = "This derivation shows Kepler's empirical law follows from Newton's laws"
    )

    return StrategyResult(
        true,
        result,
        Dict(),
        true,
        0.99,
        reasoning
    )
end

function general_derivation(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "General derivation requested")
    push!(reasoning, "Please specify what you would like to derive:")
    push!(reasoning, "  - Rocket equation (Tsiolkovsky)")
    push!(reasoning, "  - Vis-viva equation")
    push!(reasoning, "  - Kepler's laws")
    push!(reasoning, "  - Other (specify equations and target)")

    result = (
        status = :awaiting_specification,
        available_derivations = [
            "rocket_equation",
            "vis_viva",
            "keplers_laws"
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
