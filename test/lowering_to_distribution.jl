@testitem "an exact lowering reads back as its named family" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: lowering_to_distribution

    # The three shapes `lower` emits exactly keep their Distributions.jl name.
    @test lowering_to_distribution(lower(Exponential(2.0))) ==
        Exponential(2.0)

    back = lowering_to_distribution(lower(Gamma(3.0, 1.5)))
    @test back isa Gamma
    @test shape(back) ≈ 3.0
    @test scale(back) ≈ 1.5

    # A single phase is an Exponential however it was built.
    @test lowering_to_distribution(Coxian([0.5], [0.0])) == Exponential(2.0)
end

@testitem "a law with no family name comes back as a PhaseTypeDist" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: lowering_to_distribution

    # c² > 1 fits a branching PhaseType, which has no named family.
    d = Gamma(0.5, 1.0)
    pd = lowering_to_distribution(lower(d))
    @test pd isa PhaseTypeDist

    # The hyperexponential fit matches both moments exactly, so the wrapper
    # reports the source distribution's own mean and variance.
    @test mean(pd) ≈ mean(d)
    @test var(pd) ≈ var(d)
end

@testitem "PhaseTypeDist behaves as a continuous distribution" begin
    using LoweredDistributions, Distributions, Random
    using LoweredDistributions: lowering_to_distribution

    pd = lowering_to_distribution(lower(Gamma(0.5, 1.0)))

    @test minimum(pd) == 0.0
    @test maximum(pd) == Inf
    @test insupport(pd, 1.0)
    @test !insupport(pd, -1.0)

    # cdf and ccdf are complementary, and the density is non-negative.
    for t in (0.1, 0.5, 1.0, 4.0)
        @test cdf(pd, t) + ccdf(pd, t) ≈ 1
        @test pdf(pd, t) >= 0
        @test logpdf(pd, t) ≈ log(pdf(pd, t))
    end
    @test pdf(pd, -1.0) == 0
    @test ccdf(pd, -1.0) == 1

    # Sampling agrees with the closed-form mean.
    rng = MersenneTwister(42)
    draws = [rand(rng, pd) for _ in 1:50_000]
    @test all(>=(0), draws)
    @test sum(draws) / length(draws) ≈ mean(pd) rtol = 0.05
end

@testitem "projecting onto a named family is idempotent under lower" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: lowering_to_distribution

    # The honest contract: re-lowering a projection returns the same lowering.
    # `lowering_to_distribution(lower(d), F) == d` is NOT a law and is checked
    # to fail below, because `lower` quantises the phase count.
    for d in (LogNormal(0.0, 0.5), Gamma(2.5, 1.0), Weibull(2.0, 1.0))
        l = lower(d)
        projected = lowering_to_distribution(l, Gamma)
        again = lower(projected)
        @test [s.rate for s in again.stages] ≈ [s.rate for s in l.stages] rtol =
            1.0e-8
        @test [s.stages for s in again.stages] == [s.stages for s in l.stages]
    end

    # The mean survives the round trip; the variance is quantised to 1/k.
    d = Gamma(2.5, 1.0)
    back = lowering_to_distribution(lower(d), Gamma)
    @test mean(back) ≈ mean(d)
    @test !isapprox(var(back), var(d); rtol = 1.0e-3)
end

@testitem "a target family recovers the source when both moments survive" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: lowering_to_distribution

    # c² > 1 takes the hyperexponential branch, which preserves mean and
    # variance exactly, so any two-moment-identified family comes back exactly.
    d = Gamma(0.5, 1.0)
    back = lowering_to_distribution(lower(d), Gamma)
    @test mean(back) ≈ mean(d)
    @test var(back) ≈ var(d)

    # An unsupported family says so rather than guessing.
    @test_throws ArgumentError lowering_to_distribution(lower(d), Weibull)
end

@testitem "an absorbing CTMC reads as a phase type, a joint one does not" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: ctmc

    # lower(::Exponential) is a two-state absorbing chain.
    pt = PhaseType(lower(Exponential(2.0)))
    @test length(pt.α) == 1
    @test only(pt.S) ≈ -0.5

    # Two absorbing states is the Parallel / Choose shape: no scalar law.
    joint = ctmc(:a => (:b => 1.0, :c => 1.0))
    @test_throws ArgumentError PhaseType(joint)
end

@testitem "PhaseTypeDist reports its own bounds and a compact show" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: lowering_to_distribution

    pd = lowering_to_distribution(lower(Gamma(0.5, 1.0)))

    # minimum/maximum are called directly here rather than only through
    # insupport, which the earlier continuous-distribution test already uses.
    @test Base.minimum(pd) == 0.0
    @test Base.maximum(pd) == Inf

    # Nothing else in the package calls `show` on a PhaseTypeDist.
    @test repr(pd) == "PhaseTypeDist(2 phases)"
end

@testitem "a multi-phase Coxian samples by jumping between phases" begin
    using LoweredDistributions, Distributions, Random
    using LoweredDistributions: lowering_to_distribution

    # Phase 1 exits at rate 2.0, splitting 50/50 between absorbing and moving
    # to phase 2 (rate 1.0, always absorbing). That inter-phase move is a
    # branch the earlier hyperexponential (never-branching-back) sampler test
    # cannot reach, and length(c.rates) > 1 takes lowering_to_distribution's
    # Coxian method to PhaseTypeDist rather than the single-phase Exponential.
    c = Coxian([2.0, 1.0], [0.5, 0.0])
    pd = lowering_to_distribution(c)
    @test pd isa PhaseTypeDist

    # mean = 1/2 (phase 1) + 1/2 * 1/1 (half the time, phase 2 too) = 1.0.
    @test mean(pd) ≈ 1.0

    rng = MersenneTwister(1)
    draws = [rand(rng, pd) for _ in 1:20_000]
    @test all(>=(0), draws)
    @test sum(draws) / length(draws) ≈ mean(pd) rtol = 0.05
end

@testitem "_from_moments projects onto Exponential, Normal and LogNormal" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: lowering_to_distribution

    # A c² > 1 lowering has no family name of its own; project it onto the
    # three closed-form families not exercised by the Gamma round-trip tests
    # above.
    l = lower(Gamma(0.5, 1.0))
    m, v = mean(lowering_to_distribution(l)), var(lowering_to_distribution(l))

    exp_back = lowering_to_distribution(l, Exponential)
    @test exp_back isa Exponential
    @test mean(exp_back) ≈ m

    normal_back = lowering_to_distribution(l, Normal)
    @test normal_back isa Normal
    @test mean(normal_back) ≈ m
    @test var(normal_back) ≈ v

    lognormal_back = lowering_to_distribution(l, LogNormal)
    @test lognormal_back isa LogNormal
    @test mean(lognormal_back) ≈ m
    @test var(lognormal_back) ≈ v
end

@testitem "lowering_to_distribution reads a CTMC and a single-phase \
           PhaseType directly" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: ctmc, lowering_to_distribution

    # lower(::Exponential) is the only public producer of both shapes, so the
    # CTMC and single-phase PhaseType methods are otherwise only exercised
    # through that composition. Build each input directly instead.
    m = ctmc(:on => (:absorbed => 0.5))
    @test lowering_to_distribution(m) == Exponential(2.0)

    pt = PhaseType([1.0], reshape([-0.5], 1, 1))
    @test lowering_to_distribution(pt) == Exponential(2.0)

    # A single-stage ErlangChain reads back as Exponential; a heterogeneous
    # ErlangChain has no named family and reads back as PhaseTypeDist.
    @test lowering_to_distribution(ErlangChain([ChainStage(:a, 0.5, 1)])) ==
        Exponential(2.0)
    het = ErlangChain([ChainStage(:a, 2.0, 1), ChainStage(:b, 1.0, 2)])
    het_dist = lowering_to_distribution(het)
    @test het_dist isa PhaseTypeDist
    @test mean(het_dist) ≈ 1 / 2 + 2 / 1
    @test var(het_dist) ≈ 1 / 4 + 2 / 1

    # A degenerate CTMC with only an absorbing state has no transient phases.
    only_absorbed = CTMC((:absorbed,), zeros(1, 1), nothing)
    @test_throws ArgumentError PhaseType(only_absorbed)
end

@testitem "A defective PhaseTypeDist carries its occurrence probability" begin
    using LoweredDistributions, Distributions, ForwardDiff, Random
    using LoweredDistributions: ctmc, lowering_to_distribution
    using ConvolvedDistributions: occurrence_probability

    # Thin a one-phase chain: the event occurs with probability 0.4.
    base = ctmc(:a => (:event => 1.0))
    m = LoweredDistributions._thinned(base, 0.4)
    @test_throws ArgumentError PhaseType(m)

    d = lowering_to_distribution(m)
    @test d isa LoweredDistributions.PhaseTypeDist
    @test occurrence_probability(d) ≈ 0.4
    @test cdf(d, 50.0) ≈ 0.4 rtol = 1.0e-10
    @test ccdf(d, 0.0) ≈ 1
    @test pdf(d, 1.0) ≈ 0.4 * exp(-1.0)
    @test logpdf(d, 1.0) ≈ log(0.4) - 1.0

    # An unthinned chain still reads back as a plain family.
    @test lowering_to_distribution(base) isa Exponential

    # A chain can also be left for :noevent on the way.
    leaky = ctmc(
        :a => (:b => 1.0, :noevent => 0.5),
        :b => (:event => 2.0, :noevent => 2.0)
    )
    law = lowering_to_distribution(leaky)
    @test occurrence_probability(law) ≈ (1.0 / 1.5) * (2.0 / 4.0)
    @test mean(law) ≈ 1 / 1.5 + 1 / 4.0
    many = ctmc(:a => (:x => 1.0, :y => 1.0, :noevent => 0.5))
    @test_throws "needs one absorbing state" lowering_to_distribution(many)
    # The type of the law does not depend on the numbers.
    for p in (0.4, 1.0)
        may = ctmc(:a => (:event => p, :noevent => 1 - p))
        read = @inferred lowering_to_distribution(may)
        @test read isa PhaseTypeDist
        @test occurrence_probability(read) ≈ p
    end
    # Nor does the slope of its cdf in the chance of the event, which is the cdf
    # of the delay, at a chance of one too.
    whole = cdf(lowering_to_distribution(lower(Gamma(2.0, 1.0))), 3.0)
    for p in (0.4, 1.0)
        slope = ForwardDiff.derivative(p) do q
            m = ctmc(
                :a => (:b => 1.0,), :b => (:event => q, :noevent => 1 - q)
            )
            return cdf(lowering_to_distribution(m), 3.0)
        end
        @test slope ≈ whole
    end
    @test (@inferred lowering_to_distribution(base)) isa Exponential
    @test_throws "never occurs" lowering_to_distribution(
        ctmc(:a => (:noevent => 1.0,))
    )

    # Draws are `missing` with the remaining probability.
    rng = MersenneTwister(1)
    draws = [rand(rng, d) for _ in 1:2000]
    @test count(ismissing, draws) / 2000 ≈ 0.6 atol = 0.05
    @test mean(skipmissing(draws)) ≈ 1.0 atol = 0.1
    @test mean(d) ≈ 1.0
end

@testitem "PhaseTypeDist keeps both tails accurate" begin
    using LoweredDistributions, Distributions

    # A single exponential phase has closed forms to compare against.
    pd = PhaseTypeDist(PhaseType(lower(Exponential(2.0))), 1.0)

    # The left tail: `1 - ccdf` would return 0 or lose most digits here.
    for t in (1.0e-12, 1.0e-8, 1.0e-4)
        @test cdf(pd, t) ≈ -expm1(-t / 2) rtol = 1.0e-10
    end
    @test cdf(pd, 0.0) == 0
    @test cdf(pd, -1.0) == 0

    # The right tail: the density underflows to zero, the log density does not.
    t = 3000.0
    @test pdf(pd, t) == 0
    @test logpdf(pd, t) ≈ log(0.5) - t / 2 rtol = 1.0e-10
    @test logpdf(pd, -1.0) == -Inf

    # A multi-phase law agrees with the Gamma it was built from, in the left
    # tail too, where the cdf is a small difference of large terms.
    ep = PhaseTypeDist(PhaseType(lower(Gamma(3.0, 1.5))), 1.0)
    g = Gamma(3.0, 1.5)
    for t in (1.0e-8, 1.0e-6, 1.0e-4, 1.0e-2, 0.3, 2.0, 40.0)
        @test cdf(ep, t) ≈ cdf(g, t) rtol = 1.0e-10
        @test pdf(ep, t) ≈ pdf(g, t) rtol = 1.0e-10
        @test logpdf(ep, t) ≈ logpdf(g, t) rtol = 1.0e-10
    end
end

@testitem "MatrixExponential reduces to PhaseTypeDist for the exit-rate vector" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: lowering_to_distribution

    pt = PhaseType([0.6, 0.4], [-3.0 1.0; 0.5 -2.0])
    v = -pt.S * ones(2)
    d = MatrixExponential(pt.α, pt.S, v)
    ref = lowering_to_distribution(pt)
    for t in (0.1, 0.7, 2.5)
        @test pdf(d, t) ≈ pdf(ref, t)
        @test cdf(d, t) ≈ cdf(ref, t)
        @test logpdf(d, t) ≈ logpdf(ref, t)
        @test ccdf(d, t) ≈ ccdf(ref, t)
    end
    @test mean(d) ≈ mean(ref)
    @test var(d) ≈ var(ref)
end

@testitem "MatrixExponential with a general exit vector" begin
    using LoweredDistributions, Distributions, Random

    S = [-2.0 2.0; 0.0 -2.0]
    d = MatrixExponential([1.0, 0.0], S, [0.0, 1.0])
    # Only the second stage transmits: Gamma(2, 1/2) shifted by nothing.
    ref = Gamma(2.0, 0.5)
    for t in (0.2, 1.0, 3.0)
        @test pdf(d, t) ≈ pdf(ref, t)
        @test cdf(d, t) ≈ cdf(ref, t)
    end
    @test mean(d) ≈ 1.0
    @test var(d) ≈ 0.5
    @test cdf(d, 0.0) == 0.0
    @test pdf(d, -1.0) == 0.0
    @test quantile(d, 0.5) ≈ quantile(ref, 0.5) rtol = 1.0e-8
    rng = Random.Xoshiro(1)
    xs = [rand(rng, d) for _ in 1:4000]
    @test mean(xs) ≈ 1.0 atol = 0.05
end

@testitem "MatrixExponential validates its arguments" begin
    using LoweredDistributions

    S = [-2.0 2.0; 0.0 -2.0]
    @test_throws ArgumentError MatrixExponential([1.0, 0.0], S, [0.0])
    @test_throws ArgumentError MatrixExponential([0.5, 0.0], S, [0.0, 1.0])
    @test_throws ArgumentError MatrixExponential([1.0, 0.0], S, [-1.0, 1.0])
    @test_throws ArgumentError MatrixExponential([1.0, 0.0], S, [0.0, 0.0])
end

@testitem "MatrixExponential moment generating function matches Gamma" begin
    using LoweredDistributions, Distributions

    # Only the second stage transmits, so the law is Gamma(2, 1/2).
    d = MatrixExponential([1.0, 0.0], [-2.0 2.0; 0.0 -2.0], [0.0, 1.0])
    ref = Gamma(2.0, 0.5)
    @test mgf(d, 0.0) ≈ 1.0
    for t in (-3.0, -0.5, 0.4, 1.5)
        @test mgf(d, t) ≈ mgf(ref, t)
    end
    for t in (-2.0, 0.3, 4.0)
        @test cf(d, t) ≈ cf(ref, t)
    end
    @test cf(d, 0.0) ≈ 1.0
end

@testitem "MatrixExponential mgf with a general exit vector" begin
    using LoweredDistributions, Distributions

    S = [-3.0 1.0; 0.5 -2.0]
    d = MatrixExponential([0.6, 0.4], S, [0.2, 1.0])
    # Trapezoid rule on the density, which the mgf must integrate against.
    h = 1.0e-3
    ts = 0.0:h:40.0
    for t in (-1.0, 0.5)
        w = [pdf(d, x) * exp(t * x) for x in ts]
        @test mgf(d, t) ≈ h * (sum(w) - (first(w) + last(w)) / 2) rtol = 1.0e-5
    end
    # The derivative at zero is the mean.
    δ = 1.0e-5
    @test (mgf(d, δ) - mgf(d, -δ)) / (2δ) ≈ mean(d) rtol = 1.0e-6
    # The exit-rate vector gives the phase-type law, here Gamma(2, 1/2).
    S2 = [-2.0 2.0; 0.0 -2.0]
    e = MatrixExponential([1.0, 0.0], S2, -S2 * ones(2))
    @test mgf(e, 0.3) ≈ mgf(Gamma(2.0, 0.5), 0.3)
end

@testitem "MatrixExponential mgf diverges at the decay rate" begin
    using LoweredDistributions, Distributions

    d = MatrixExponential([1.0, 0.0], [-2.0 2.0; 0.0 -2.0], [0.0, 1.0])
    @test_throws DomainError mgf(d, 2.0)
    @test_throws DomainError mgf(d, 3.0)
    @test isfinite(mgf(d, 1.999))
    # The Laplace transform exists for every non-negative rate.
    @test 0 < mgf(d, -50.0) < 1
end

@testitem "several draws of a delay that may not happen" begin
    using LoweredDistributions, Distributions, Random
    using LoweredDistributions: PhaseTypeDist

    phases = PhaseType(lower(Gamma(3.0, 1.5)))
    draws = rand(Xoshiro(1), PhaseTypeDist(phases, 0.4), 4000)
    @test eltype(draws) == Union{Missing, Float64}
    @test count(ismissing, draws) / 4000 ≈ 0.6 atol = 0.03
    @test mean(skipmissing(draws)) ≈ 4.5 rtol = 0.05
    certain = rand(Xoshiro(1), PhaseTypeDist(phases, 1.0), 3, 2)
    @test certain isa Matrix{Float64}
end

@testitem "a delay that may not happen has no named family" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: ctmc, lowering_to_distribution

    m = ctmc(
        :a => :b => 1.0, :noevent => (); init = (a = 0.4, noevent = 0.6)
    )
    @test_throws "may not happen" lowering_to_distribution(m, LogNormal)
    @test cdf(lowering_to_distribution(m), Inf) ≈ 0.4
end
