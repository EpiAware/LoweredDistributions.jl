@testitem "PiecewiseCTMC with unit multipliers is the base chain" begin
    using LoweredDistributions

    base = ctmc(:well => (:ill => 0.4, :dead => 0.1), :ill => (:dead => 0.3))
    m = PiecewiseCTMC(base, [1.0, 2.5], [1.0, 1.0, 1.0])
    for t in (0.0, 0.7, 1.0, 3.0, 8.0)
        @test transition_probability(m, t) ≈ transition_probability(base, t)
    end
    @test absorption_probability(m, :dead, 3.0) ≈ absorption_probability(base, :dead, 3.0)
end

@testitem "PiecewiseCTMC matches the closed form on an exponential base" begin
    using LoweredDistributions

    # Rate 1 until t = 1, then rate 3.
    m = PiecewiseCTMC(ctmc(:on => (:done => 1.0)), [1.0], [1.0, 3.0])
    surv(t) = t <= 1 ? exp(-t) : exp(-1 - 3 * (t - 1))
    for t in (0.3, 1.0, 1.4, 4.0)
        @test absorption_probability(m, :done, t) ≈ 1 - surv(t)
    end
    # A zero multiplier freezes the chain on that interval.
    g = PiecewiseCTMC(ctmc(:on => (:done => 1.0)), [1.0, 2.0], [1.0, 0.0, 1.0])
    @test absorption_probability(g, :done, 2.0) ≈ 1 - exp(-1)
    @test absorption_probability(g, :done, 3.0) ≈ 1 - exp(-2)
end

@testitem "PiecewiseCTMC validates, round-trips parameters and refuses a single generator" begin
    using LoweredDistributions

    base = ctmc(:on => (:done => 1.0))
    @test_throws ArgumentError PiecewiseCTMC(base, [1.0], [1.0])
    @test_throws ArgumentError PiecewiseCTMC(base, [2.0, 1.0], [1.0, 1.0, 1.0])
    @test_throws ArgumentError PiecewiseCTMC(base, [0.0], [1.0, 1.0])
    @test_throws ArgumentError PiecewiseCTMC(base, [1.0], [1.0, -1.0])
    m = PiecewiseCTMC(base, [1.0], [1.0, 3.0])
    p = LoweredDistributions.parameters(m)
    @test p.multipliers == [1.0, 3.0]
    @test LoweredDistributions.update(m, p) == m
    m2 = LoweredDistributions.update(m, [2.0, 1.0, 5.0])
    @test m2.multipliers == [1.0, 5.0]
    @test m2.chain.Q[1, 2] == 2.0
    @test_throws ArgumentError LoweredDistributions.update(m, [1.0])
    @test_throws ArgumentError LoweredDistributions._generator(m)
    @test_throws ArgumentError transition_probability(m, -1.0)
    @test repr(m) == "PiecewiseCTMC(2 states, 2 intervals)"
end

@testitem "ode_problem of a PiecewiseCTMC matches the transition probability" begin
    using LoweredDistributions, SciMLBase, OrdinaryDiffEqTsit5

    base = ctmc(:well => (:ill => 0.4, :dead => 0.1), :ill => (:dead => 0.3))
    m = PiecewiseCTMC(base, [1.0, 2.5], [1.0, 2.0, 0.5])
    prob = ode_problem(m, (0.0, 4.0))
    sol = solve(prob, Tsit5(); dt = 0.01, adaptive = false, save_everystep = false)
    @test sol[:, end] ≈ vec(transition_probability(m, 4.0)[1, :]) rtol = 1.0e-7
    # A start state other than the first is honoured through `u0`.
    p2 = ode_problem(m, (0.0, 4.0); u0 = [0.0, 1.0, 0.0])
    s2 = solve(p2, Tsit5(); dt = 0.01, adaptive = false, save_everystep = false)
    @test s2[:, end] ≈ vec(transition_probability(m, 4.0)[2, :]) rtol = 1.0e-7
end
