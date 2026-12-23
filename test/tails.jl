# Values at small and large times, checked against closed forms.

@testitem "generators: rounding is allowed for relative to the rate" begin
    using LoweredDistributions, Distributions, Test
    using LoweredDistributions: ctmc, absorption_probability

    for rate in (1.0e-7, 1.0, 1.0e7)
        S = rate .* [-1.0 8.0; 0.0 -1.0]
        @test_throws ArgumentError PhaseType([1.0, 0.0], S)
        @test_throws ArgumentError CTMC(
            (:a, :b), rate .* [-1.0 1.1; 0.0 0.0], nothing
        )
        # Rows that miss by rounding are accepted.
        @test PhaseType([1.0, 0.0], rate .* [-0.3 0.1 + 0.2; 0.0 -1.0]) isa
            PhaseType
    end
    @test_throws ArgumentError Coxian([1.0, 0.0], [1.0, 0.0])

    # A slow state is not an absorbing one.
    slow = ctmc(:a => (:b => 1.0e-13))
    @test absorption_probability(slow, :b) ≈ 1
end

@testitem "lowered laws: both tails" begin
    using LoweredDistributions, Distributions, Test
    using LoweredDistributions: PhaseTypeDist, ctmc

    # One stage, or a chain of equal stages, against Exponential and Gamma.
    E = Exponential(1.0)
    one_stage = MatrixExponential([1.0], fill(-1.0, 1, 1), [1.0])
    chain = PiecewiseCTMC(ctmc(:on => (:off => 1.0)), [2.0], [1.0, 3.0])
    piecewise = MatrixExponential([1.0], chain, [1.0])
    for t in (1.0e-8, 0.5, 5.0, 40.0)
        @test cdf(one_stage, t) ≈ cdf(E, t)
        @test logccdf(one_stage, t) ≈ -t
        @test ccdf(piecewise, t) + cdf(piecewise, t) ≈ 1
    end
    # The weight after `t` is `exp(-2) exp(-3 (t - 2)) / 3` past the break.
    total = 1 - exp(-2) + exp(-2) / 3
    @test logccdf(piecewise, 40.0) ≈ -2 - 3 * 38 - log(3 * total)
    @test logpdf(piecewise, 2000.0) ≈ -2 - 3 * 1998 - log(total)
    @test logccdf(piecewise, 2000.0) ≈ -2 - 3 * 1998 - log(3 * total)
    # The second of two equal stages is weighted, which is a Gamma of shape two.
    two_stage = MatrixExponential([1.0, 0.0], [-2.0 2.0; 0.0 -2.0], [0.0, 1.0])
    for t in (1.0e-8, 1.0e-4, 0.6, 5.0)
        @test cdf(two_stage, t) ≈ cdf(Gamma(2.0, 0.5), t) rtol = 1.0e-12
    end

    # An Erlang time is after `t` when fewer than `k` events happen by `t`.
    log_events(j, t) = j * log(big(t)) - t - log(factorial(big(j)))
    for k in (3, 80, 150), t in (1.0e-3, 0.2, 1.0, 20.0, k + 0.5, 10.0 * k)
        law = PhaseTypeDist(lower(Gamma(float(k), 1.0), PhaseType), 1.0)
        after = sum(exp(log_events(j, t)) for j in 0:(k - 1))
        by = sum(exp(log_events(j, t)) for j in k:(k + 3000))
        log(by) > -600 && @test logcdf(law, t) ≈ log(by) rtol = 1.0e-8 atol =
            1.0e-12
        @test logccdf(law, t) ≈ log(after) rtol = 1.0e-8 atol = 1.0e-12
    end
end

@testitem "lower: very dispersed delays keep their two moments" begin
    using LoweredDistributions, Distributions, Test
    using LoweredDistributions: PhaseTypeDist

    d = LogNormal(0.0, 6.2)
    law = PhaseTypeDist(lower(d, PhaseType), 1.0)
    @test mean(law) ≈ mean(d)
    @test var(law) ≈ var(d)
end

@testitem "lower: a delay is continuous and not negative" begin
    using LoweredDistributions, Distributions, Test
    using LoweredDistributions: compartment_stages

    for target in ((), (PhaseType,))
        @test_throws "discrete" lower(Poisson(2.0), target...)
        @test_throws "cannot be negative" lower(Normal(5.0, 1.0), target...)
    end
    @test_throws "cannot be negative" lower(
        Normal(5.0, 1.0), PhaseType; phases = 3
    )
    @test_throws "discrete" compartment_stages(
        Poisson(2.0); moment_match = true
    )
end

@testitem "lower: rescaled and thinned piecewise hazards" begin
    using LoweredDistributions, Distributions, Test
    using LoweredDistributions: absorption_probability
    using ModifiedDistributions: affine, modify, piecewise_effect, thin,
        LogLink

    d = modify(
        Exponential(2.0),
        piecewise_effect(; breaks = [1.0], multipliers = [1.0, 0.5]);
        link = LogLink
    )
    base = lower(d)
    slower = lower(affine(d; scale = 3.0))
    thinned = lower(thin(d, 0.4))
    for t in (0.5, 1.0, 4.0)
        p = absorption_probability(base, :absorbed, t)
        @test p ≈ cdf(d, t)
        @test absorption_probability(slower, :absorbed, 3t) ≈ p
        @test absorption_probability(thinned, :absorbed, t) ≈ 0.4 * p
    end
end

@testitem "final_size differentiates in the infection rate" begin
    using LoweredDistributions, Distributions, ForwardDiff, Test
    using LoweredDistributions: final_size

    share(β) = pdf(final_size(2, β, Exponential(1.0)), 2)
    @test ForwardDiff.derivative(share, 0.5) ≈ 1 / 1.5^2
end

@testitem "composed trees: parallel starts and exact phase types" begin
    using LoweredDistributions, Distributions, ComposedDistributions, Test
    using LoweredDistributions: transition_probability

    # A delay more variable than an exponential starts in either of two phases.
    G, E = Gamma(0.5, 2.0), Exponential(1.0)
    alone = PhaseTypeDist(lower(G), 1.0)
    joint = lower(parallel(:a => G, :b => E))
    done(m, t, tag) = sum(
        (m.init' * transition_probability(m, t))[
            [occursin(tag, string(s)) for s in m.states],
        ]
    )
    for t in (0.1, 1.0, 5.0)
        @test done(joint, t, "a_absorbed") ≈ cdf(alone, t)
        @test done(joint, t, "b_absorbed") ≈ cdf(E, t)
        first_of_two = lower(choose(:a => G, :b => E))
        @test done(first_of_two, t, "a_absorbed") ≈ cdf(alone, t)
        @test done(first_of_two, t, "b_") ≈ 0 atol = 1.0e-12
    end

    for tree in (
            sequential(:a => E, :b => Exponential(4.0)),
            compete(:a => Gamma(2.0, 1.0), :b => E),
            resolve(:a => (G, 0.3), :b => E),
        )
        exact, target = lower(tree), lower(tree, PhaseType)
        @test target.S ≈ exact.S
        @test target.α ≈ exact.α
        @test length(lower(tree, PhaseType; phases = 3).α) == 3
    end
    @test_throws ArgumentError lower(parallel(:a => G, :b => E), PhaseType)
end

@testitem "lowered laws: values at infinity" begin
    using LoweredDistributions, Distributions, Test
    using ComposableRecurrences: delay_lags
    using LoweredDistributions: PhaseTypeDist, ctmc

    α, S = [1.0, 0.0], [-2.0 2.0; 0.0 -2.0]
    stages = ctmc(:a => (:b => 2.0), :b => (:done => 2.0))
    chain = PiecewiseCTMC(stages, [1.0], [1.0, 1.0])
    phase = PhaseType(α, S)
    G = Gamma(2.0, 0.5)
    for law in (
            MatrixExponential(α, S, [0.0, 1.0]),
            MatrixExponential(α, chain, [0.0, 1.0]), PhaseTypeDist(phase, 1.0),
        )
        for f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
            @test f(law, Inf) == f(G, Inf)
        end
        @test delay_lags(law) == delay_lags(G)
        @test_throws DomainError cdf(law, NaN)
    end

    # An event that may never happen.
    law = PhaseTypeDist(phase, 0.6)
    @test cdf(law, Inf) == 0.6
    @test ccdf(law, Inf) ≈ 0.4
    @test logccdf(law, Inf) ≈ log(0.4)
    @test quantile(law, 0.6) == Inf
    @test isfinite(quantile(law, 0.59))
end

# Enzyme's forward mode can return a wrong gradient, without an error, for an
# objective whose return type does not infer.
@testitem "objectives that lower a delay inside a sum infer" begin
    using LoweredDistributions, Distributions, ComposedDistributions, Test
    using LoweredDistributions: absorption_probability, ctmc, final_size,
        PhaseTypeDist

    law(phases) = PhaseTypeDist(phases, 1.0)
    chain(θ) = sequential(:a => Gamma(2.0, θ[1]), :b => Exponential(θ[2]))
    race(θ) = compete(:a => Gamma(2.0, θ[1]), :b => Exponential(θ[2]))
    objectives = (
        (θ, t) -> logpdf(law(lower(Gamma(3.0, θ[1]), PhaseType)), t),
        (θ, t) -> logpdf(law(lower(chain(θ), PhaseType)), t),
        (θ, t) -> logpdf(law(lower(race(θ), PhaseType)), t),
        (θ, t) -> t * absorption_probability(
            ctmc(:i => (:r => θ[1], :d => θ[2])), :d
        ),
        (θ, t) -> t * logpdf(final_size(3, θ[1], Exponential(θ[2])), 2),
    )
    total(f, θ, times) = sum(t -> f(θ, t), times)
    for f in objectives
        @test @inferred(total(f, [2.0, 0.6], (1.0, 1.5))) isa Float64
    end
end
