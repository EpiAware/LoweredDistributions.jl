# The steps a sampler can try far from the data: a delay so long or so short
# that its rate rounds to zero or overflows.

@testitem "extreme steps: a delay that never ends has no density" begin
    using LoweredDistributions, Distributions, ComposedDistributions, Test
    using LoweredDistributions: PhaseTypeDist, lowering_to_distribution

    tree(l, i) = lower(
        sequential(:latent => Gamma(2.0, l / 2), :ill => Gamma(3.0, i / 3))
    )
    function generation(l, i)
        chain = PhaseType(tree(l, i))
        return MatrixExponential(chain.α, chain.S, [0.0, 0, 1, 1, 1])
    end
    function check(law)
        # The limit, as `Gamma(2.0, Inf)` has it.
        for f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
            @test f(law, 4.0) == f(Gamma(2.0, Inf), 4.0)
        end
        @test mean(law) == Inf
        @test quantile(law, 0.3) == Inf
    end
    for (l, i) in ((Inf, Inf), (Inf, 3.0), (3.0, Inf), (1.0e300, 3.0))
        check(lowering_to_distribution(tree(l, i)))
    end
    for (l, i) in ((Inf, Inf), (Inf, 3.0), (1.0e300, 3.0))
        check(generation(l, i))
    end
    @test logpdf(generation(3.0, Inf), 4.0) == -Inf
    for long in (
            Exponential(Inf), Gamma(2.0, Inf), Gamma(0.5, Inf),
            LogNormal(800.0, 0.7), LogNormal(800.0, 1.2),
        )
        check(lowering_to_distribution(lower(long)))
        check(PhaseTypeDist(lower(long, PhaseType), 1.0))
        check(PhaseTypeDist(lower(long, PhaseType; phases = 3), 1.0))
    end
end

@testitem "extreme steps: a delay of no length can be lowered" begin
    using LoweredDistributions, Distributions, Test
    using LoweredDistributions: lowering_to_distribution

    for short in (
            Exponential(1.0e-310), Gamma(2.0, 1.0e-310), Gamma(0.5, 1.0e-310),
            Gamma(2.0, 0.0; check_args = false), LogNormal(-800.0, 0.7),
        )
        law = lowering_to_distribution(lower(short))
        @test cdf(law, 4.0) == 1
        @test mean(law) < 1.0e-90
        @test logpdf(law, 4.0) < -1.0e90
    end
end

@testitem "extreme steps: the shape is kept where the moments overflow" begin
    using LoweredDistributions, Distributions, Test

    phases(d) = length(lower(d, PhaseType).α)
    for scale in (1.0e-310, 1.0e-200, 1.0, 1.0e200, Inf)
        @test phases(Gamma(5.0, scale)) == 5
        @test phases(Gamma(0.4, scale)) == 2
    end
    @test phases(LogNormal(800.0, 0.5)) == phases(LogNormal(0.0, 0.5))
end

@testitem "extreme steps: a law written by hand still has its checks" begin
    using LoweredDistributions, Distributions, Test
    using LoweredDistributions: ChainStage, with_parameters

    @test_throws "must be positive" ChainStage(:ill, 0.0, 2)
    @test_throws "must be positive" ChainStage(:ill, -1.0, 2)
    @test_throws "must be positive" Coxian([1.0, 0.0], [1.0, 0.0])
    @test_throws "must be negative" PhaseType(
        [1.0, 0.0], [-1.0 1.0; 0.0 0.0]
    )
    @test_throws "must be positive" with_parameters(
        lower(Gamma(2.0, 1.0)), (; rates = [0.0])
    )
end

@testitem "extreme steps: a gradient with no error" begin
    using LoweredDistributions, Distributions, ComposedDistributions, Test
    using LoweredDistributions: lowering_to_distribution
    using ForwardDiff

    function score(x)
        chain = lower(
            sequential(
                :latent => Gamma(2.0, exp(x[1]) / 2),
                :ill => Gamma(3.0, exp(x[2]) / 3)
            )
        )
        return logpdf(lowering_to_distribution(chain), 4.0)
    end
    for x in ([800.0, 1.0], [1.0, 800.0], [800.0, 800.0])
        @test score(x) == -Inf
        @test ForwardDiff.gradient(score, x) == [0, 0]
    end
end

@testitem "extreme steps: a stage far shorter than the rest is refused" begin
    using LoweredDistributions, Distributions, ComposedDistributions, Test
    using LoweredDistributions: lowering_to_distribution, ctmc,
        transition_probability

    tree(l, i) = lowering_to_distribution(
        lower(
            sequential(
                :latent => Gamma(2.0, l / 2), :ill => Gamma(3.0, i / 3)
            )
        )
    )
    # These would come out finite and wrong, some of them above zero.
    for (l, i) in (
                (2.86e-65, 1.87e-92), (1.0e-310, 3.0), (3.0, 1.0e-310),
                (1.0e-13, 3.0),
            ), f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
        @test_throws "one stage is far shorter" f(tree(l, i), 4.0)
    end
    # Short stages alone, or short enough only to be hard, are not refused.
    @test logpdf(tree(1.0e-310, 1.0e-310), 4.0) < -1.0e90
    m = 0.7312345
    for t in (4.1, 43.7)
        @test logpdf(tree(1.0e-9, 3m), t) ≈ logpdf(Gamma(3.0, m), t) rtol =
            1.0e-6
    end
    quick = ctmc(:a => (:b => 1.0e20), :b => (:c => 1.0))
    @test_throws "one stage is far shorter" transition_probability(quick, 4.0)
end

@testitem "extreme steps: delays counted by day" begin
    using LoweredDistributions, Distributions, CensoredDistributions, Test
    using LoweredDistributions: PhaseTypeDist
    using ForwardDiff

    function daily(scale)
        law = PhaseTypeDist(lower(Gamma(3.0, scale), PhaseType), 1.0)
        return double_interval_censored(law, Uniform(0, 1); interval = 1)
    end
    @test all(==(-Inf), logpdf(daily(Inf), 0:10))
    @test all(iszero, pdf(daily(Inf), 0:10))
    score(x) = sum(logpdf(daily(exp(x[1])), [2, 5]))
    @test score([800.0]) == -Inf
    @test ForwardDiff.gradient(score, [800.0]) == [0]
end
