@testitem "lowered laws are renewal kernels" begin
    using LoweredDistributions, Distributions, Test
    using CensoredDistributions
    using ComposableRecurrences: delay_masses
    using ConvolvedDistributions: convolved
    using EpiAwareADTools: map_params, primal_distribution
    using ForwardDiff
    using LoweredDistributions: PhaseTypeDist, ctmc

    # Three spellings of a Gamma(2, 0.5): two stages of rate 2, all the weight
    # on the second. The chain's rate is the same before and after its break.
    function laws(rate)
        α, S = [1.0, 0.0], [-rate rate; zero(rate) -rate]
        stages = ctmc(:a => (:b => rate), :b => (:done => rate))
        return (
            MatrixExponential(α, S, [0.0, 1.0]),
            MatrixExponential(
                α, PiecewiseCTMC(stages, [1.0], [1.0, 1.0]), [0.0, 1.0]
            ),
            PhaseTypeDist(PhaseType(α, S), 1.0),
        )
    end
    same(rate) = Gamma(2.0, 1 / rate)
    share(d) = sum(abs2, delay_masses(d, 6))

    @test quantile(PhaseTypeDist(laws(2.0)[3].pt, 0.5), 0.7) == Inf
    for (k, law) in enumerate(laws(2.0))
        @test delay_masses(law, 6) ≈ delay_masses(same(2.0), 6)
        @test cdf(convolved(law, Exponential(1.0)), 3.0) ≈
            cdf(convolved(same(2.0), Exponential(1.0)), 3.0)
        @test quantile(law, 0.4) ≈ quantile(same(2.0), 0.4)
        # The quantile scales as the inverse of the rate.
        slope = ForwardDiff.derivative(r -> quantile(laws(r)[k], 0.4), 2.0)
        @test slope ≈ -quantile(same(2.0), 0.4) / 2
        slope = ForwardDiff.derivative(r -> share(laws(r)[k]), 2.0)
        @test slope ≈ ForwardDiff.derivative(r -> share(same(r)), 2.0)

        # The copy without derivatives keeps the law and drops the AD type.
        tracked = laws(ForwardDiff.Dual(2.0, 1.0))[k]
        @test partype(tracked) <: ForwardDiff.Dual
        plain = primal_distribution(tracked)
        @test partype(plain) === Float64
        @test cdf(plain, 0.7) ≈ cdf(law, 0.7)
        # A derivative at the edge of what a parameter may be, such as a
        # probability of one, is no reason to refuse the law.
        moved = map_params(p -> ForwardDiff.Dual(p, 1.0), law)
        @test partype(moved) <: ForwardDiff.Dual
    end
end
