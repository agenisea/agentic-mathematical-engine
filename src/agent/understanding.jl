"""
Intent understanding and query parsing.
"""

"""
    understand(query::String, ctx::AgentContext) -> Intent

Parse a natural language query into a structured intent.
"""
function understand(query::String, ctx::AgentContext)::Intent
    # Normalize query
    query_lower = lowercase(strip(query))

    # Detect intent type based on keywords
    intent_type = detect_intent_type(query_lower)

    # Extract entities
    entities = extract_entities(query, intent_type)

    # Extract constraints
    constraints = extract_constraints(query)

    # Extract preferences
    preferences = extract_preferences(query)

    # Calculate confidence based on clarity of intent
    confidence = calculate_understanding_confidence(query, intent_type, entities)

    return Intent(
        intent_type,
        query,
        entities,
        constraints,
        preferences,
        confidence
    )
end

"""Detect the type of intent from the query."""
function detect_intent_type(query::String)::IntentType
    # Trajectory/orbital mechanics keywords
    trajectory_keywords = ["trajectory", "orbit", "hohmann", "transfer", "launch",
                          "mission", "mars", "moon", "jupiter", "satellite",
                          "delta-v", "delta v", "deltav"]

    # Stability analysis keywords
    stability_keywords = ["stable", "stability", "equilibrium", "eigenvalue",
                         "lagrange", "libration", "l1", "l2", "l3", "l4", "l5"]

    # Symbolic manipulation keywords
    symbolic_keywords = ["simplify", "expand", "factor", "solve", "equation",
                        "derivative", "differentiate", "integrate", "integral"]

    # Numerical computation keywords
    numerical_keywords = ["ode", "pde", "differential equation", "numerical",
                         "simulate", "n-body", "nbody"]

    # Optimization keywords
    optimization_keywords = ["optimize", "optimal", "minimum", "maximum",
                            "minimize", "maximize", "best"]

    # Physics keywords
    physics_keywords = ["heat", "wave", "maxwell", "electric", "magnetic",
                       "fluid", "navier", "quantum", "schrodinger", "temperature"]

    # Derivation keywords
    derivation_keywords = ["derive", "derivation", "prove", "show that", "proof"]

    # Check for matches
    if any(k -> occursin(k, query), trajectory_keywords)
        return TRAJECTORY_DESIGN
    elseif any(k -> occursin(k, query), stability_keywords)
        return STABILITY_ANALYSIS
    elseif any(k -> occursin(k, query), derivation_keywords)
        return DERIVATION
    elseif any(k -> occursin(k, query), optimization_keywords)
        return OPTIMIZATION
    elseif any(k -> occursin(k, query), physics_keywords)
        return PHYSICS_SIMULATION
    elseif any(k -> occursin(k, query), numerical_keywords)
        return NUMERICAL_COMPUTATION
    elseif any(k -> occursin(k, query), symbolic_keywords)
        return SYMBOLIC_MANIPULATION
    else
        return GENERAL
    end
end

"""Extract entities from the query."""
function extract_entities(query::String, intent_type::IntentType)::Dict{Symbol, Any}
    entities = Dict{Symbol, Any}()

    # Extract celestial bodies
    bodies = [:earth, :mars, :jupiter, :saturn, :venus, :mercury, :neptune, :uranus, :moon, :sun]
    for body in bodies
        if occursin(string(body), lowercase(query))
            if !haskey(entities, :bodies)
                entities[:bodies] = Symbol[]
            end
            push!(entities[:bodies], body)
        end
    end

    # Extract numbers with units
    # Pattern: number followed by unit (km, m, s, kg, etc.)
    number_pattern = r"(\d+\.?\d*)\s*(km|m|s|kg|au|day|days|year|years|km/s)"i
    for m in eachmatch(number_pattern, query)
        value = parse(Float64, m.captures[1])
        unit_str = lowercase(m.captures[2])

        if unit_str == "km"
            if !haskey(entities, :distances)
                entities[:distances] = []
            end
            push!(entities[:distances], value * 1u"km")
        elseif unit_str == "km/s"
            if !haskey(entities, :velocities)
                entities[:velocities] = []
            end
            push!(entities[:velocities], value * 1u"km/s")
        elseif unit_str in ("day", "days")
            if !haskey(entities, :times)
                entities[:times] = []
            end
            push!(entities[:times], value * 1u"d")
        elseif unit_str in ("year", "years")
            if !haskey(entities, :times)
                entities[:times] = []
            end
            push!(entities[:times], value * 365.25u"d")
        end
    end

    # Extract years (for launch windows)
    year_pattern = r"\b(20\d{2})\b"
    for m in eachmatch(year_pattern, query)
        if !haskey(entities, :years)
            entities[:years] = Int[]
        end
        push!(entities[:years], parse(Int, m.captures[1]))
    end

    # Extract mathematical expressions (basic pattern)
    if intent_type == SYMBOLIC_MANIPULATION
        # Look for expressions like "x^2 + 2x" or "sin(x)"
        expr_pattern = r"[xyz]\s*[\^*/+-]\s*\d*|sin|cos|tan|exp|log"i
        if occursin(expr_pattern, query)
            entities[:has_expression] = true
        end
    end

    return entities
end

"""Extract constraints from the query."""
function extract_constraints(query::String)::Dict{Symbol, Any}
    constraints = Dict{Symbol, Any}()

    # Minimum/maximum constraints
    if occursin("minimum", lowercase(query)) || occursin("minimize", lowercase(query))
        constraints[:objective] = :minimize
    elseif occursin("maximum", lowercase(query)) || occursin("maximize", lowercase(query))
        constraints[:objective] = :maximize
    end

    # Fuel/propellant constraints
    if occursin("fuel", lowercase(query))
        constraints[:fuel_limited] = true
    end

    # Time constraints
    time_constraint = r"within\s+(\d+)\s*(day|days|month|months|year|years)"i
    m = match(time_constraint, query)
    if m !== nothing
        value = parse(Float64, m.captures[1])
        unit = lowercase(m.captures[2])
        if startswith(unit, "day")
            constraints[:max_time] = value * 1u"d"
        elseif startswith(unit, "month")
            constraints[:max_time] = value * 30u"d"
        elseif startswith(unit, "year")
            constraints[:max_time] = value * 365.25u"d"
        end
    end

    return constraints
end

"""Extract preferences from the query."""
function extract_preferences(query::String)::Dict{Symbol, Any}
    preferences = Dict{Symbol, Any}()

    # Detail level
    if occursin("detail", lowercase(query)) || occursin("explain", lowercase(query))
        preferences[:detail_level] = :verbose
    end

    # Verification preference
    if occursin("verify", lowercase(query)) || occursin("check", lowercase(query))
        preferences[:verify] = true
    end

    return preferences
end

"""Calculate confidence in understanding."""
function calculate_understanding_confidence(query::String, intent_type::IntentType, entities::Dict)::Float64
    confidence = 0.5  # Base confidence

    # Higher confidence if we detected a specific intent type
    if intent_type != GENERAL
        confidence += 0.2
    end

    # Higher confidence if we extracted entities
    if !isempty(entities)
        confidence += 0.1 * min(length(entities), 3)
    end

    # Lower confidence for very short or very long queries
    word_count = length(split(query))
    if word_count < 3
        confidence -= 0.2
    elseif word_count > 50
        confidence -= 0.1
    end

    return clamp(confidence, 0.1, 0.95)
end
