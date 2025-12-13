"""
LaTeX generation utilities.
"""

"""
    to_latex(expr)

Convert a symbolic expression to LaTeX string.
"""
function to_latex(expr)::String
    # Placeholder - will use Latexify.jl when available
    string(expr)
end

"""
    to_latex(value, units)

Format a value with units in LaTeX.
"""
function to_latex(value::Number, units::String)::String
    if abs(value) > 1e4 || (abs(value) < 1e-3 && value != 0)
        exp = floor(Int, log10(abs(value)))
        mantissa = value / 10^exp
        return "$(round(mantissa, sigdigits=4)) \\times 10^{$exp} \\, \\mathrm{$units}"
    else
        return "$(round(value, sigdigits=4)) \\, \\mathrm{$units}"
    end
end

"""
    equation_block(expr)

Wrap an expression in a LaTeX equation block.
"""
function equation_block(expr)::String
    "\\begin{equation}\n$(to_latex(expr))\n\\end{equation}"
end

"""
    align_block(equations::Vector)

Create a LaTeX align block from multiple equations.
"""
function align_block(equations::Vector)::String
    lines = ["\\begin{align}"]
    for (i, eq) in enumerate(equations)
        suffix = i < length(equations) ? " \\\\" : ""
        push!(lines, "  $(to_latex(eq))$suffix")
    end
    push!(lines, "\\end{align}")
    join(lines, "\n")
end

"""
    matrix_to_latex(M)

Convert a matrix to LaTeX.
"""
function matrix_to_latex(M::AbstractMatrix)::String
    lines = ["\\begin{pmatrix}"]
    for i in 1:size(M, 1)
        row = join([to_latex(M[i,j]) for j in 1:size(M, 2)], " & ")
        suffix = i < size(M, 1) ? " \\\\" : ""
        push!(lines, "  $row$suffix")
    end
    push!(lines, "\\end{pmatrix}")
    join(lines, "\n")
end

"""
    vector_to_latex(v; column=true)

Convert a vector to LaTeX.
"""
function vector_to_latex(v::AbstractVector; column::Bool=true)::String
    if column
        lines = ["\\begin{pmatrix}"]
        for (i, x) in enumerate(v)
            suffix = i < length(v) ? " \\\\" : ""
            push!(lines, "  $(to_latex(x))$suffix")
        end
        push!(lines, "\\end{pmatrix}")
        return join(lines, "\n")
    else
        inner = join([to_latex(x) for x in v], " & ")
        return "\\begin{pmatrix} $inner \\end{pmatrix}"
    end
end

"""
Greek letter mapping for variable names.
"""
const GREEK_LETTERS = Dict(
    "alpha" => "\\alpha",
    "beta" => "\\beta",
    "gamma" => "\\gamma",
    "delta" => "\\delta",
    "epsilon" => "\\epsilon",
    "zeta" => "\\zeta",
    "eta" => "\\eta",
    "theta" => "\\theta",
    "iota" => "\\iota",
    "kappa" => "\\kappa",
    "lambda" => "\\lambda",
    "mu" => "\\mu",
    "nu" => "\\nu",
    "xi" => "\\xi",
    "pi" => "\\pi",
    "rho" => "\\rho",
    "sigma" => "\\sigma",
    "tau" => "\\tau",
    "upsilon" => "\\upsilon",
    "phi" => "\\phi",
    "chi" => "\\chi",
    "psi" => "\\psi",
    "omega" => "\\omega",
    "Gamma" => "\\Gamma",
    "Delta" => "\\Delta",
    "Theta" => "\\Theta",
    "Lambda" => "\\Lambda",
    "Xi" => "\\Xi",
    "Pi" => "\\Pi",
    "Sigma" => "\\Sigma",
    "Phi" => "\\Phi",
    "Psi" => "\\Psi",
    "Omega" => "\\Omega",
)

"""
    greek(name::String)

Convert a Greek letter name to LaTeX.
"""
function greek(name::String)::String
    get(GREEK_LETTERS, name, name)
end

# Export
export to_latex, equation_block, align_block, matrix_to_latex, vector_to_latex, greek
