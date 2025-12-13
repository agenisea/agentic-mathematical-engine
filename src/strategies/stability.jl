"""
Stability analysis strategy for dynamical systems.
"""

"""
Strategy for stability analysis problems.
"""
struct StabilityAnalysisStrategy <: Strategy end

function applicable(::StabilityAnalysisStrategy, intent::Intent)::Bool
    intent.type == STABILITY_ANALYSIS
end

function confidence(::StabilityAnalysisStrategy, intent::Intent)::Float64
    0.85
end

function execute(::StabilityAnalysisStrategy, intent::Intent, ctx::AgentContext)
    reasoning = String[]

    push!(reasoning, "Beginning stability analysis")

    # Check for Lagrange point analysis
    query_lower = lowercase(intent.description)
    is_lagrange = occursin("lagrange", query_lower) || any(occursin, ["l1", "l2", "l3", "l4", "l5"], Ref(query_lower))

    if is_lagrange
        return analyze_lagrange_stability(intent, ctx, reasoning)
    end

    # General dynamical system stability
    return analyze_general_stability(intent, ctx, reasoning)
end

function analyze_lagrange_stability(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Detected Lagrange point stability analysis")

    # Determine which Lagrange point
    query_lower = lowercase(intent.description)
    lagrange_point = if occursin("l4", query_lower) || occursin("l5", query_lower)
        occursin("l4", query_lower) ? :L4 : :L5
    elseif occursin("l1", query_lower)
        :L1
    elseif occursin("l2", query_lower)
        :L2
    elseif occursin("l3", query_lower)
        :L3
    else
        :L4  # Default to L4
    end

    push!(reasoning, "Analyzing stability of $lagrange_point Lagrange point")

    # Get system bodies
    bodies = get(intent.entities, :bodies, [:sun, :earth])
    primary = length(bodies) >= 1 ? bodies[1] : :sun
    secondary = length(bodies) >= 2 ? bodies[2] : :earth

    push!(reasoning, "System: $primary - $secondary")

    # Get mass ratio
    m1 = get_mass(primary)
    m2 = get_mass(secondary)

    if m1 === nothing || m2 === nothing
        return StrategyResult(false, nothing, Dict(), false, 0.0,
            vcat(reasoning, ["Could not find masses for bodies"]))
    end

    mu = ustrip(m2) / (ustrip(m1) + ustrip(m2))
    push!(reasoning, "Mass ratio μ = $mu")

    # For L4/L5: stable if μ < μ_critical ≈ 0.0385
    mu_critical = (1 - sqrt(23/27)) / 2  # Routh criterion

    if lagrange_point in (:L4, :L5)
        is_stable = mu < mu_critical
        push!(reasoning, "Routh stability criterion: μ < μ_crit = $(round(mu_critical, digits=4))")
        push!(reasoning, "μ = $(mu) $(is_stable ? "<" : "≥") $(mu_critical)")

        # Compute eigenvalues for L4/L5 in CR3BP
        # Linearized equations give characteristic equation
        # For L4/L5: eigenvalues are purely imaginary when stable

        # In the stable case, eigenvalues are ±iω₁, ±iω₂
        if is_stable
            # Frequencies depend on μ
            # ω₁ ≈ 1 (fast, synodic period)
            # ω₂ ≈ √(27μ(1-μ)/4) (slow, libration)
            omega1 = 1.0
            omega2 = sqrt(27 * mu * (1 - mu) / 4)

            eigenvalues = [im * omega1, -im * omega1, im * omega2, -im * omega2]

            push!(reasoning, "Eigenvalues: ±$(round(omega1, digits=4))i, ±$(round(omega2, digits=4))i")
            push!(reasoning, "All eigenvalues purely imaginary → LINEAR STABILITY (center)")

            # Libration periods
            T1 = 2π / omega1  # In normalized units ≈ orbital period
            T2 = 2π / omega2  # Long period libration

            push!(reasoning, "Oscillation periods: T₁ ≈ 1 orbital period, T₂ ≈ $(round(T2, digits=1)) orbital periods")
        else
            push!(reasoning, "System is UNSTABLE (μ exceeds Routh limit)")
            eigenvalues = nothing
        end

        # Physical interpretation
        push!(reasoning, "")
        push!(reasoning, "Physical interpretation:")
        if is_stable
            push!(reasoning, "Objects near $lagrange_point execute quasi-periodic motion")
            push!(reasoning, "This explains existence of Trojan asteroids")
        else
            push!(reasoning, "Objects would drift away from $lagrange_point over time")
        end

        result = (
            lagrange_point = lagrange_point,
            system = "$primary-$secondary",
            mass_ratio = mu,
            critical_mass_ratio = mu_critical,
            is_stable = is_stable,
            stability_type = is_stable ? :center : :unstable,
            eigenvalues = is_stable ? eigenvalues : nothing
        )

        return StrategyResult(
            true,
            result,
            Dict(:mu => mu, :mu_critical => mu_critical),
            true,
            0.98,  # High confidence for L4/L5 - classical result
            reasoning
        )

    else
        # L1, L2, L3 are always unstable (saddle points)
        push!(reasoning, "$lagrange_point is a collinear Lagrange point")
        push!(reasoning, "Collinear points (L1, L2, L3) are always UNSTABLE (saddle type)")
        push!(reasoning, "They have one unstable eigenvalue direction")

        result = (
            lagrange_point = lagrange_point,
            system = "$primary-$secondary",
            mass_ratio = mu,
            is_stable = false,
            stability_type = :saddle,
            note = "Collinear Lagrange points require station-keeping"
        )

        return StrategyResult(
            true,
            result,
            Dict(:mu => mu),
            true,
            0.95,
            reasoning
        )
    end
end

function analyze_general_stability(intent::Intent, ctx::AgentContext, reasoning::Vector{String})
    push!(reasoning, "Performing general dynamical system stability analysis")

    # This would involve:
    # 1. Getting the dynamical system equations
    # 2. Finding equilibrium points
    # 3. Computing the Jacobian
    # 4. Eigenvalue analysis

    push!(reasoning, "Step 1: Identify dynamical system")
    push!(reasoning, "Step 2: Find equilibrium points")
    push!(reasoning, "Step 3: Compute Jacobian at equilibrium")
    push!(reasoning, "Step 4: Eigenvalue analysis")

    # Placeholder result - full implementation would parse the system
    result = (
        analysis_type = :general,
        status = :requires_system_specification,
        note = "Please provide the dynamical system equations"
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
