@testitem "ctmc assembles a valid generator matrix" begin
    using LoweredDistributions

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

    @test_throws ArgumentError ctmc(:a => (:b => -0.1))
end

@testitem "ctmc needs at least one spec" begin
    using LoweredDistributions

    @test_throws ArgumentError ctmc()
end

@testitem "transition_probability is a stochastic matrix" begin
    using LoweredDistributions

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

    m = ctmc(:a => (:b => 1.0))
    @test_throws ArgumentError transition_probability(m, -1.0)
end

@testitem "transition_probability matches a two-state analytic solution" begin
    using LoweredDistributions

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

    m = ctmc(:a => (:b => 1.0))
    @test state_index(m, :a) == 1
    @test state_index(m, :b) == 2
    @test state_index(m, :c) === nothing
end

@testitem "ctmc rejects a malformed generator" begin
    using LoweredDistributions

    @test_throws ArgumentError CTMC((:a, :b), [-1.0 2.0; 0.0 0.0])
    @test_throws ArgumentError CTMC((:a, :b), [1.0 -1.0; 1.0 -1.0])
    @test_throws ArgumentError CTMC((:a,), [1.0 0.0; 0.0 1.0])
end

@testitem "ctmc supports NamedTuple edges, Float32 rates, and ForwardDiff" begin
    using LoweredDistributions
    using ForwardDiff

    # Mixed Pair, Tuple, and NamedTuple transition specs + duplicate edge accumulation.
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
    @test_throws ArgumentError absorption_probability(m, :recovered; from = :nowhere)
    @test_throws ArgumentError absorption_probability(m, :recovered, -1.0)

    # A closed class never absorbs, so the long-run form refuses.
    k = ctmc(:a => (:b => 1.0), :b => (:a => 1.0), :d => (:e => 1.0))
    @test_throws ArgumentError absorption_probability(k, :e; from = :a)
end
