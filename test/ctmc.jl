@testitem "ctmc assembles a valid generator matrix" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc

    m = ctmc(
        :well => (:ill => 0.2),
        :ill => (:well => 0.3, :dead => 0.1)
    )
    @test m isa CTMC
    @test m.states == (:well, :ill, :dead)
    for i in 1:3
        @test sum(m.Q[i, :]) ≈ 0 atol = 1.0e-10
    end
    @test m.Q[1, 2] == 0.2
    @test m.Q[2, 1] == 0.3
    @test m.Q[2, 3] == 0.1
end

@testitem "ctmc rejects negative rates" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc

    @test_throws ArgumentError ctmc(:a => (:b => -0.1))
end

@testitem "ctmc needs at least one spec" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc

    @test_throws ArgumentError ctmc()
end

@testitem "transition_probability is a stochastic matrix" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, transition_probability

    m = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))
    P = transition_probability(m, 2.0)
    for i in 1:3
        @test sum(P[i, :]) ≈ 1 atol = 1.0e-8
        @test all(P[i, :] .>= -1.0e-10)
    end
    P0 = transition_probability(m, 0.0)
    @test P0 ≈ [1.0 0 0; 0 1 0; 0 0 1] atol = 1.0e-10
    # The dead state is absorbing.
    @test P[3, 3] ≈ 1 atol = 1.0e-10
end

@testitem "transition_probability rejects a negative time gap" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, transition_probability

    m = ctmc(:a => (:b => 1.0))
    @test_throws ArgumentError transition_probability(m, -1.0)
end

@testitem "transition_probability matches a two-state analytic solution" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, transition_probability

    λ, μ = 0.4, 0.25
    m = ctmc(:a => (:b => λ), :b => (:a => μ))
    t = 3.0
    P = transition_probability(m, t)
    s = λ + μ
    @test P[1, 1] ≈ (μ + λ * exp(-s * t)) / s atol = 1.0e-8
    @test P[1, 2] ≈ (λ - λ * exp(-s * t)) / s atol = 1.0e-8
end

@testitem "state_index finds a state or returns nothing" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, state_index

    m = ctmc(:a => (:b => 1.0))
    @test state_index(m, :a) == 1
    @test state_index(m, :b) == 2
    @test state_index(m, :c) === nothing
end

@testitem "ctmc rejects a malformed generator" begin
    using LoweredDistributions

    @test_throws ArgumentError CTMC((:a, :b), [-1.0 2.0; 0.0 0.0], nothing)
    @test_throws ArgumentError CTMC((:a, :b), [1.0 -1.0; 1.0 -1.0], nothing)
    @test_throws ArgumentError CTMC((:a,), [1.0 0.0; 0.0 1.0], nothing)
end

@testitem "ctmc supports NamedTuple edges, Float32 rates, and ForwardDiff" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, transition_probability
    using ForwardDiff

    # Mixed Pair, Tuple, and NamedTuple transition specs + duplicate edge
    # accumulation.
    m = ctmc(
        :well => (:ill => 0.2f0),
        :ill => (well = 0.3f0, dead = 0.05f0),
        :ill => (:dead => 0.05f0)
    )
    @test m.states == (:well, :ill, :dead)
    @test eltype(m.Q) == Float64
    @test m.Q[2, 3] ≈ 0.1f0

    @test_throws ArgumentError ctmc(1 => (:b => 0.1))
    @test_throws ArgumentError ctmc(:a => (2 => 0.1))

    g = ForwardDiff.gradient(
        θ -> transition_probability(
            ctmc(:well => (:ill => θ[1]), :ill => (well = θ[2], dead = θ[3])),
            5.0
        )[1, 2],
        [0.2, 0.3, 0.1]
    )
    @test all(isfinite, g) && any(!=(0), g)
end

@testitem "absorption_probability reads outcomes off by name" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, transition_probability, state_index,
        absorption_probability

    m = ctmc(:active => (:recovered => 0.3, :failed => 0.1))

    # Long run: the competing rates split the mass.
    @test absorption_probability(m, :recovered) ≈ 0.75
    @test absorption_probability(m, :failed) ≈ 0.25

    # At a time, it matches the transition matrix entry.
    P = transition_probability(m, 5.0)
    @test absorption_probability(m, :recovered, 5.0) ≈
        P[state_index(m, :active), state_index(m, :recovered)]
    @test absorption_probability(m, :recovered, 0.0) == 0
    @test absorption_probability(m, :recovered, 1.0e3) ≈ 0.75

    # A chain with a transient detour and a chosen start state.
    n = ctmc(
        :a => (:b => 1.0),
        :b => (:a => 0.5, :win => 1.0, :lose => 0.5),
    )
    @test absorption_probability(n, :win) + absorption_probability(n, :lose) ≈ 1
    @test absorption_probability(n, :win; from = :b) ≈
        absorption_probability(n, :win, 1.0e3; from = :b)
    @test absorption_probability(n, :win; from = :win) == 1
    @test absorption_probability(n, :win; from = :lose) == 0

    # Refusals: not a state, not absorbing, bad horizon.
    @test_throws ArgumentError absorption_probability(m, :nowhere)
    @test_throws ArgumentError absorption_probability(n, :a)
    @test_throws ArgumentError absorption_probability(
        m, :recovered; from = :nowhere
    )
    @test_throws ArgumentError absorption_probability(m, :recovered, -1.0)

    # A closed class never absorbs, so the long-run form refuses.
    k = ctmc(:a => (:b => 1.0), :b => (:a => 1.0), :d => (:e => 1.0))
    @test_throws ArgumentError absorption_probability(k, :e; from = :a)
end

@testitem "CTMC carries an optional initial distribution" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, ode_problem
    using SciMLBase: ODEProblem

    # Without `init` the chain starts in its first state.
    plain = ctmc(:a => (:b => 1.0))
    @test plain.init === nothing

    m = ctmc(:a => (:b => 1.0), :c => (:b => 2.0); init = (a = 0.25, c = 0.75))
    @test m.init == [0.25, 0.0, 0.75]
    @test ctmc(
        :a => (:b => 1.0), :c => (:b => 2.0); init = (:a => 0.25, :c => 0.75)
    ).init ==
        m.init

    # The distribution is checked.
    @test_throws ArgumentError ctmc(:a => (:b => 1.0); init = (nowhere = 1.0,))
    @test_throws ArgumentError ctmc(:a => (:b => 1.0); init = (a = 0.5,))
    @test_throws ArgumentError ctmc(
        :a => (:b => 1.0); init = (a = 1.5, b = -0.5)
    )
    # Built directly, the vector must match the number of states.
    Q = [-1.0 1.0; 0.0 0.0]
    @test_throws ArgumentError CTMC((:a, :b), Q, [1.0])
    @test CTMC((:a, :b), Q, [0.5, 0.5]).init == [0.5, 0.5]

    # It is part of the model: equality, `with_parameters` and the backends see
    # it.
    @test m != ctmc(:a => (:b => 1.0), :c => (:b => 2.0))
    params = LoweredDistributions.parameters(m)
    @test LoweredDistributions.with_parameters(m, params).init == m.init
    prob = ode_problem(m, (0.0, 1.0))
    @test prob.u0 == [0.25, 0.0, 0.75]
    @test ode_problem(plain, (0.0, 1.0)).u0 == [1.0, 0.0]
end

@testitem "absorption_probability and PhaseType follow the initial distribution" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, absorption_probability

    # Two start states that both absorb at :done, one after a detour.
    m = ctmc(
        :a => (:done => 1.0, :lost => 1.0), :c => (:done => 3.0, :lost => 1.0);
        init = (a = 0.5, c = 0.5)
    )
    @test absorption_probability(m, :done) ≈ 0.5 * 0.5 + 0.5 * 0.75
    @test absorption_probability(m, :done; from = :c) ≈ 0.75
    @test absorption_probability(m, :done, 1.0e3) ≈
        absorption_probability(m, :done)

    # A proper phase-type takes its alpha from the transient mass.
    e = ctmc(:a => (:x => 1.0), :b => (:x => 2.0); init = (a = 0.4, b = 0.6))
    @test PhaseType(e).α == [0.4, 0.6]

    # Mass on an absorbing state means the event may never happen.
    d = ctmc(:a => (:x => 1.0); init = (a = 0.5, x = 0.5))
    @test_throws ArgumentError PhaseType(d)
end

@testitem "final_size matches the closed form for small households" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: final_size

    β, γ = 0.7, 0.5
    fs2 = final_size(2, β, Exponential(inv(γ)))
    @test pdf(fs2, 1) ≈ γ / (β + γ)
    @test pdf(fs2, 2) ≈ β / (β + γ)

    fs3 = final_size(3, β, Exponential(inv(γ)))
    p1 = γ / (2β + γ)
    p2 = 2β / (2β + γ) * (γ / (β + γ))^2
    @test pdf(fs3, 1) ≈ p1
    @test pdf(fs3, 2) ≈ p2
    @test pdf(fs3, 3) ≈ 1 - p1 - p2
    @test support(fs3) == 1:3 || collect(support(fs3)) == [1, 2, 3]
end

@testitem "final_size matches the epidemic built as a chain" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: absorption_probability, ctmc, final_size

    n, β, γ = 5, 0.4, 0.5
    size(k) = Symbol("size_", k)
    state(s, i) = Symbol("s", s, "i", i)
    specs = [
        state(s, i) => (
            (i == 1 ? size(n - s) : state(s, i - 1)) => i * γ,
            (s > 0 ? ((state(s - 1, i + 1) => β * s * i),) : ())...,
        ) for s in (n - 1):-1:0 for i in 1:(n - s)
    ]
    chain = ctmc(specs...)
    law = final_size(n, β, Exponential(inv(γ)))
    for k in 1:n
        @test pdf(law, k) ≈ absorption_probability(chain, size(k))
    end
    # A household far too large for the chain above.
    large = final_size(500, 0.02, Exponential(2.0))
    @test sum(probs(large)) ≈ 1
end

@testitem "final_size is one with no transmission and grows with β" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: final_size

    fs0 = final_size(4, 0.0, Exponential(2.0))
    @test pdf(fs0, 1) ≈ 1.0
    low = mean(final_size(4, 0.1, Exponential(2.0)))
    high = mean(final_size(4, 1.0, Exponential(2.0)))
    @test 1 < low < high < 4
    @test sum(pdf(final_size(5, 0.4, Exponential(2.0)), k) for k in 1:5) ≈ 1
    @test_throws ArgumentError final_size(0, 0.4, Exponential(2.0))
    @test_throws ArgumentError final_size(3, -0.1, Exponential(2.0))
end

@testitem "long-run absorption stays a probability" begin
    using LoweredDistributions
    using LoweredDistributions: absorption_probability, ctmc, with_parameters

    # Rates fourteen orders apart, where solving with a difference gave 1.0008.
    slow = ctmc(
        :a => (:b => 1.0, :won => 1.0e-14), :b => (:a => 1.0, :lost => 3.0e-14)
    )
    won = absorption_probability(slow, :won; from = :b)
    @test won ≈ 0.25 rtol = 1.0e-10
    @test absorption_probability(slow, :lost; from = :b) ≈ 0.75 rtol = 1.0e-10
    one_way = ctmc(:a => (:b => 1.0, :c => 1.0e-14), :b => (:c => 1.0))
    @test absorption_probability(one_way, :c) == 1

    # An infinite horizon is the long run.
    @test absorption_probability(slow, :won, Inf) ==
        absorption_probability(slow, :won)
    trapped = ctmc(
        :a => (:b => 1.0, :d => 1.0), :b => (:c => 1.0), :c => (:b => 1.0)
    )
    @test_throws "never left" absorption_probability(trapped, :d)
end

@testitem "a chain needs different state names" begin
    using LoweredDistributions
    using LoweredDistributions: CTMC

    @test_throws "must be different" CTMC(
        (:a, :a), [-1.0 1.0; 0.0 0.0], nothing
    )
end
