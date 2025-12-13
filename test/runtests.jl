"""
Main test runner for AgenticMathematicalEngine.
"""

using Test
using AgenticMathematicalEngine

@testset "AgenticMathematicalEngine Tests" begin
    # Unit tests
    include("unit/test_types.jl")
    include("unit/test_tools.jl")
    include("unit/test_planning.jl")
    include("unit/test_verification.jl")
    include("unit/test_parallel.jl")

    # Integration tests
    include("integration/test_trajectory_problems.jl")
    include("integration/test_stability_problems.jl")
    include("integration/test_physics_problems.jl")

    # Validation tests
    include("validation/test_known_results.jl")
    include("validation/test_reference_problems.jl")
end
