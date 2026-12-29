# The gradient of a score at a step far from the data, where a delay never
# ends: it is zero, and not an error or `NaN`.

@testmodule ExtremeSteps begin
    using ADFixtures: backends
    using CensoredDistributions: double_interval_censored
    using ComposedDistributions: sequential
    using DifferentiationInterface: value_and_gradient
    using LoweredDistributions
    using LoweredDistributions: PhaseTypeDist
    using LoweredDistributions.Distributions: Gamma, Uniform, logcdf,
        logpdf, pdf
    using ForwardDiff, ReverseDiff, Enzyme, Mooncake

    # The mean times to being infectious and to recovery, both fitted.
    function score(x)
        chain = PhaseType(
            lower(
                sequential(
                    :latent => Gamma(2.0, x[1] / 2),
                    :ill => Gamma(3.0, x[2] / 3)
                )
            )
        )
        infection = MatrixExponential(chain.α, chain.S, [0.0, 0, 1, 1, 1])
        recovery = PhaseTypeDist(chain, 1.0)
        return logpdf(infection, 4.0) + logpdf(recovery, 4.0) +
            logcdf(recovery, 9.0)
    end
    # Counts by day, each expected from the days before it. A chance of zero for
    # every day passes back a slope that is not finite.
    function renewal(x)
        chain = PhaseType(lower(Gamma(3.0, x[1] / 3)))
        infection = MatrixExponential(chain.α, chain.S, [0.0, 1, 1])
        chances = pdf(
            double_interval_censored(infection, Uniform(0, 1); interval = 1),
            1:4
        )
        cases = [10.0, 14, 21, 30, 40]
        return sum(3:5) do t
            expected = x[2] * sum(chances[k] * cases[t - k] for k in 1:(t - 1))
            cases[t] * log(expected) - expected
        end
    end
    const USUAL = [2.0, 3.0]
    const NEVER = ([Inf, 3.0], [3.0, Inf], [Inf, Inf], [1.0e300, 3.0])

    function gradient(name, x, f::F = score) where {F}
        backend = only(b.backend for b in backends() if b.name == name)
        return value_and_gradient(f, backend, x)
    end
    function is_right(name)
        value, slope = gradient(name, USUAL)
        value ≈ score(USUAL) || return false
        slope ≈ ForwardDiff.gradient(score, USUAL) || return false
        last(gradient(name, USUAL, renewal)) ≈
            ForwardDiff.gradient(renewal, USUAL) || return false
        first(gradient(name, [Inf, 3.0], renewal)) == -Inf || return false
        return all(x -> gradient(name, x) == (-Inf, [0.0, 0.0]), NEVER)
    end
end

@testitem "extreme steps: ForwardDiff" tags = [
    :ad, :forwarddiff,
] setup = [ExtremeSteps] begin
    using ForwardDiff
    @test ExtremeSteps.is_right("ForwardDiff")
    # Against differences that share no derivative rule.
    x, h = ExtremeSteps.USUAL, 1.0e-6
    differences = map(1:2) do i
        step = [j == i ? h : 0.0 for j in 1:2]
        (ExtremeSteps.score(x + step) - ExtremeSteps.score(x - step)) / 2h
    end
    @test ForwardDiff.gradient(ExtremeSteps.score, x) ≈ differences rtol =
        1.0e-6
end

@testitem "extreme steps: ReverseDiff (tape)" tags = [
    :ad, :reversediff,
] setup = [ExtremeSteps] begin
    @test ExtremeSteps.is_right("ReverseDiff (tape)")
end

@testitem "extreme steps: ReverseDiff (compiled)" tags = [
    :ad, :reversediff_compiled,
] setup = [ExtremeSteps] begin
    using ForwardDiff, ReverseDiff
    @test ExtremeSteps.is_right("ReverseDiff (compiled)")
    # A tape from either kind of step is right at the other.
    (; score, USUAL, NEVER) = ExtremeSteps
    slope = ForwardDiff.gradient(score, USUAL)
    @testset "recorded at $recorded" for recorded in (USUAL, NEVER...)
        tape = ReverseDiff.compile(ReverseDiff.GradientTape(score, recorded))
        @test ReverseDiff.gradient!(zeros(2), tape, USUAL) ≈ slope
        for x in NEVER
            @test ReverseDiff.gradient!(zeros(2), tape, x) == [0, 0]
        end
        days = ReverseDiff.compile(
            ReverseDiff.GradientTape(ExtremeSteps.renewal, recorded)
        )
        @test ReverseDiff.gradient!(zeros(2), days, USUAL) ≈
            ForwardDiff.gradient(ExtremeSteps.renewal, USUAL)
        @test_throws "one stage is far shorter" ReverseDiff.gradient!(
            zeros(2), tape, [2.0, 1.0e-310]
        )
    end
end

@testitem "extreme steps: Mooncake reverse" tags = [
    :ad, :mooncake, :mooncake_reverse,
] setup = [ExtremeSteps] begin
    @test ExtremeSteps.is_right("Mooncake reverse")
end

@testitem "extreme steps: Mooncake forward" tags = [
    :ad, :mooncake, :mooncake_forward,
] setup = [ExtremeSteps] begin
    @test ExtremeSteps.is_right("Mooncake forward")
end

@testitem "extreme steps: Enzyme reverse" tags = [
    :ad, :enzyme, :enzyme_reverse,
] setup = [ExtremeSteps] begin
    @test ExtremeSteps.is_right("Enzyme reverse")
end

@testitem "extreme steps: Enzyme forward" tags = [
    :ad, :enzyme, :enzyme_forward,
] setup = [ExtremeSteps] begin
    @test ExtremeSteps.is_right("Enzyme forward")
end
