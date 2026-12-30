# PACKAGE-OWNED — scaffold writes this once and never overwrites it.
#
# Per-backend AD gradient test items. Each backend is its own `@testitem`,
# tagged so the per-backend CI can select it with a tag filter (e.g.
# `julia test/ad/runtests.jl enzyme_reverse`). The harness wiring lives in the
# managed `setup.jl`; the SCENARIOS come from the package's own `ADFixtures`
# registry. This starter seed is generated from `_AD_BACKENDS` (the kit's
# single source of truth for the AD infra) at scaffold time, so it covers
# every backend the kit knows about; add/trim backends and categories to
# match the package afterwards (this file is write-once).

@testitem "ForwardDiff gradients (marginal)" tags = [:ad, :forwarddiff] setup = [ADHelpers] begin
    test_working_backend("ForwardDiff")
end

@testitem "ReverseDiff (tape) gradients (marginal)" tags = [:ad, :reversediff] setup = [ADHelpers] begin
    test_working_backend("ReverseDiff (tape)")
end

@testitem "ReverseDiff (compiled) gradients (marginal)" tags = [:ad, :reversediff_compiled] setup = [ADHelpers] begin
    test_working_backend("ReverseDiff (compiled)")
end

@testitem "Enzyme forward gradients (marginal)" tags = [:ad, :enzyme, :enzyme_forward] setup = [ADHelpers] begin
    test_working_backend("Enzyme forward")
end

@testitem "Enzyme reverse gradients (marginal)" tags = [:ad, :enzyme, :enzyme_reverse] setup = [ADHelpers] begin
    test_working_backend("Enzyme reverse")
end

@testitem "Mooncake reverse gradients (marginal)" tags = [:ad, :mooncake, :mooncake_reverse] setup = [ADHelpers] begin
    test_working_backend("Mooncake reverse")
end

@testitem "Mooncake forward gradients (marginal)" tags = [:ad, :mooncake, :mooncake_forward] setup = [ADHelpers] begin
    test_working_backend("Mooncake forward")
end

# A failed extension precompile only warns when the trigger package loads, and
# the generic AD path still gives the right gradient, so the backends above
# pass without the matrix-exponential rules.
# This item fails on a missing extension.
@testitem "AD rule extensions load" tags = [:ad, :forwarddiff] begin
    using LoweredDistributions
    using EpiAwareADTools
    using ChainRulesCore, ReverseDiff, Mooncake, Enzyme

    @test Base.get_extension(
        LoweredDistributions, :LoweredDistributionsReverseDiffExt
    ) isa Module
    # The matrix exponential rules live in EpiAwareADTools.
    for name in (
            :EpiAwareADToolsChainRulesCoreExt,
            :EpiAwareADToolsReverseDiffExt,
            :EpiAwareADToolsMooncakeExt,
            :EpiAwareADToolsEnzymeExt,
        )
        @test Base.get_extension(EpiAwareADTools, name) isa Module
    end
end

# A tape recorded at one point must be right at a distant one, where the laws
# choose another series or another interval.
@testitem "ReverseDiff compiled: a replay far from the recording" tags = [
    :ad, :reversediff_compiled,
] begin
    using LoweredDistributions, ForwardDiff, ReverseDiff
    using LoweredDistributions: PhaseTypeDist, ctmc
    using LoweredDistributions.Distributions: Exponential, ccdf, cdf, logccdf,
        logcdf, logpdf, pdf, quantile
    using ConvolvedDistributions: convolved

    rates(x) = [-x[1] x[1]; zero(x[1]) -x[2]]
    laws = (
        x -> PhaseTypeDist(PhaseType([1.0, 0.0], rates(x)), 1.0),
        x -> MatrixExponential([1.0, 0.0], rates(x), [x[3], 1.0]),
        x -> MatrixExponential(
            [1.0, 0.0], PiecewiseCTMC(
                ctmc(:a => (:b => x[1]), :b => (:done => x[2])),
                [1.0, 1.2 + x[3]], [1.0, 0.5, 1.5]
            ), [0.5, 1.0]
        ),
    )
    points = (
        [0.05, 0.06, 0.3], [4.0, 5.0, 0.3], [1.0, 0.9, 2.5], [0.4, 20.0, 0.1],
        [300.0, 2.0, 0.3],
    )
    summed(d, t) = cdf(convolved(d, Exponential(1.0)), t)
    functions = (pdf, logpdf, cdf, logcdf, ccdf, logccdf, quantile, summed)
    for law in laws, f in functions
        scores = f === quantile ? (x -> f(law(x), 0.6),) :
            (x -> f(law(x), 1.7), x -> f(law(x), 0.1 + 2 * x[3]))
        for score in scores, recorded in points
            tape = ReverseDiff.GradientTape(score, recorded)
            tape = ReverseDiff.compile(tape)
            for x in points
                replayed = ReverseDiff.gradient!(zeros(3), tape, x)
                @test replayed ≈ ForwardDiff.gradient(score, x) rtol = 1.0e-8
            end
        end
    end
end

# A score with a value has a gradient, and one that is not zero everywhere, or
# the scenario would test nothing. A replayed tape gives it too.
@testitem "ReverseDiff compiled: every scenario, replayed elsewhere" tags = [
    :ad, :reversediff_compiled,
] begin
    using ADFixtures, ForwardDiff, ReverseDiff

    function is_scored(f, x)
        try
            return isfinite(f(x))
        catch e
            e isa ArgumentError || rethrow()
            return false
        end
    end
    @testset "$(scenario.name)" for scenario in ADFixtures.scenarios()
        f, x = scenario.f, scenario.x
        points = filter(
            p -> is_scored(f, p), [
                x, 1.7 .* x, [isodd(i) ? 2.5v : 0.4v for (i, v) in pairs(x)],
                [isodd(i) ? 0.4v : 2.5v for (i, v) in pairs(x)],
            ]
        )
        @test length(points) > 1
        gradients = [ForwardDiff.gradient(f, p) for p in points]
        @test all(g -> all(isfinite, g), gradients)
        @test any(g -> maximum(abs, g) > 1.0e-12, gradients)
        for recorded in points
            tape = ReverseDiff.compile(ReverseDiff.GradientTape(f, recorded))
            for (p, gradient) in zip(points, gradients)
                replayed = ReverseDiff.gradient!(zero(p), tape, p)
                @test replayed ≈ gradient rtol = 1.0e-7
            end
        end
    end
end

# Add latent (or other) scenario groups as the package needs, e.g.:
# @testitem "ForwardDiff gradients (latent)" tags=[:ad, :forwarddiff]
# setup=[ADHelpers] begin
#     test_working_backend("ForwardDiff"; category = :latent)
# end

# A tape keeps the fit `lower` chose when it was recorded, so a replay that
# needs another is an error, not the score of the first fit.
@testitem "ReverseDiff compiled: a replay that needs another fit" tags = [
    :ad, :reversediff_compiled,
] begin
    using LoweredDistributions, ForwardDiff, ReverseDiff
    using LoweredDistributions: lowering_to_distribution
    using LoweredDistributions.Distributions: Gamma, LogNormal, logpdf

    score(l) = logpdf(lowering_to_distribution(l), 2.0)
    fits = (
        x -> score(lower(LogNormal(x[1], x[2]), PhaseType)),
        x -> score(lower(LogNormal(x[1], x[2]))),
        x -> score(lower(Gamma(inv(expm1(x[2]^2)), exp(x[1])))),
    )
    # Four stages in a row, or two side by side when the spread is wide.
    cases = (
        ([0.5, 0.5], [1.5, 0.48], [0.5, 0.52]),
        ([0.5, 0.5], [0.1, 0.49], [0.5, 1.2]),
        ([0.5, 1.2], [1.5, 0.9], [0.5, 0.5]),
    )
    for f in fits, (recorded, same, other) in cases
        tape = ReverseDiff.compile(ReverseDiff.GradientTape(f, recorded))
        replayed = ReverseDiff.gradient!(zeros(2), tape, same)
        @test replayed ≈ ForwardDiff.gradient(f, same) rtol = 1.0e-8
        @test_throws "phases = k" ReverseDiff.gradient!(zeros(2), tape, other)
    end
    # A fixed number of stages can be replayed anywhere.
    fixed(x) = score(lower(LogNormal(x[1], x[2]), PhaseType; phases = 3))
    tape = ReverseDiff.compile(ReverseDiff.GradientTape(fixed, [0.5, 0.5]))
    for x in ([0.5, 1.2], [1.5, 0.2])
        @test ReverseDiff.gradient!(zeros(2), tape, x) ≈
            ForwardDiff.gradient(fixed, x) rtol = 1.0e-8
    end
end
