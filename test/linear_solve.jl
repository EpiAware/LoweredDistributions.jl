@testitem "_solve matches the backslash solve" begin
    using LoweredDistributions
    using LoweredDistributions: _solve, _solve_pivots

    S = [-3.0 1.0 0.5; 0.5 -2.0 1.0; 0.2 0.3 -1.5]
    b = [1.0, 2.0, 0.5]
    @test _solve(-S, b) ≈ (-S) \ b
    @test _solve(S, b) ≈ S \ b
    x, positive = _solve_pivots(-S, b)
    @test positive
    @test x ≈ (-S) \ b
end

@testitem "_solve_pivots flags a matrix that is not an M-matrix" begin
    using LoweredDistributions
    using LoweredDistributions: _solve_pivots

    # `-S - t I` with `t` past the decay rate of `S`.
    S = [-2.0 2.0; 0.0 -2.0]
    @test last(_solve_pivots(-S - 1.0 * [1 0; 0 1], ones(2)))
    @test !last(_solve_pivots(-S - 3.0 * [1 0; 0 1], ones(2)))
    @test !last(_solve_pivots(-S - 2.0 * [1 0; 0 1], ones(2)))
end

@testitem "_solve handles a complex shift" begin
    using LoweredDistributions
    using LoweredDistributions: _solve

    S = [-3.0 1.0; 0.5 -2.0]
    N = -S - 0.7im * [1 0; 0 1]
    b = [1.0, 0.5]
    @test _solve(N, b) ≈ N \ b
end
