@testitem "a race for a chain: its first step races and the rest follows" begin
    using ComposedDistributions, Distributions
    using ConvolvedDistributions: convolved
    using LoweredDistributions: absorption_probability, state_index,
        lowering_to_distribution, transition_probability
    using ModifiedDistributions: thin

    home, icu, out = Gamma(2.0, 2.5), Gamma(2.0, 2.0), Gamma(3.0, 2.0)
    function trapezium(f, lo, hi; n = 20_000)
        h = (hi - lo) / n
        return h * (sum(f, range(lo, hi; length = n + 1)) - (f(lo) + f(hi)) / 2)
    end
    # The chance of each event by time `t`, with those of `out` scaled by `p`.
    went_home(t) = trapezium(u -> pdf(home, u) * ccdf(icu, u), 0, t)
    left(t) =
        trapezium(u -> pdf(icu, u) * ccdf(home, u) * cdf(out, t - u), 0, t)
    race(last) = compete(
        :home => home, :worse => sequential(:ward_icu => icu, :icu_out => last)
    )
    for p in (1.0, 0.4)
        tree = race(p == 1 ? out : thin(out, p))
        m, law = lower(tree, CTMC), lowering_to_distribution(lower(tree))
        for t in (0.5, 3.0, 9.0, 25.0)
            now = vec(m.init' * transition_probability(m, t))
            @test now[state_index(m, :home)] ≈ went_home(t) atol = 1.0e-6
            @test now[state_index(m, :worse)] ≈ p * left(t) atol = 1.0e-6
            @test cdf(law, t) ≈ went_home(t) + p * left(t) atol = 1.0e-6
        end
        @test (state_index(m, :noevent) !== nothing) == (p < 1)
    end
    m = lower(race(out), CTMC)
    @test m.states[5:9] == (:worse_1, :worse_2, :worse_3, :home, :worse)
    @test sum(absorption_probability(m, name) for name in (:home, :worse)) ≈ 1

    # In turn with other steps, and with a chain on each side.
    admit = Gamma(1.0, 1.5)
    after = lower(sequential(:admit => admit, :stay => race(out)), CTMC)
    @test absorption_probability(after, :home) ≈
        absorption_probability(m, :home)
    both = compete(
        :a => sequential(:x => home, :y => thin(out, 0.5)),
        :b => sequential(:x => thin(icu, 0.7), :y => out, :z => admit)
    )
    m = lower(both, CTMC)
    wins = trapezium(u -> pdf(home, u) * (1 - 0.7 * cdf(icu, u)), 0, 100)
    @test absorption_probability(m, :a) ≈ 0.5 * wins atol = 1.0e-6
    @test absorption_probability(m, :b) ≈ 1 - wins atol = 1.0e-6
    @test absorption_probability(m, :noevent) ≈ 0.5 * wins atol = 1.0e-6
    # A race that may end with no winner.
    never = compete(
        :a => sequential(:x => thin(home, 0.5), :y => out), :b => thin(icu, 0.6)
    )
    m = lower(never, CTMC)
    @test absorption_probability(m, :noevent) ≈ 0.5 * 0.4 atol = 1.0e-6
    @test cdf(lowering_to_distribution(lower(never)), 500.0) ≈ 0.8

    # A race between whole chains gives the total of each.
    whole = compete(:home => home, :out => convolved(icu, out))
    @test absorption_probability(lower(whole, CTMC), :home) >
        absorption_probability(lower(race(out), CTMC), :home)
end
