@testitem "Modified extension: loads and Affine-scale lowers" begin
    using LoweredDistributions
    using ModifiedDistributions: affine
    using Distributions

    # The extension loads once ModifiedDistributions is present.
    @test Base.get_extension(
        LoweredDistributions,
        :LoweredDistributionsModifiedDistributionsExt
    ) !== nothing

    # A pure positive rescaling divides every rate by `scale`. An Exponential
    # leaf lowers to a two-state CTMC; scaling `Y = 3X` of `Exponential(2)` is
    # `Exponential(6)`, so its generator matches lowering the scaled leaf.
    ad = affine(Exponential(2.0); scale = 3.0)
    lowered = lower(ad)
    @test lowered isa CTMC
    @test lowered.Q ≈ lower(Exponential(6.0)).Q

    # A Gamma (integer shape) lowers to an ErlangChain; scaling divides the
    # per-stage rate, matching the scaled Gamma's chain.
    ag = affine(Gamma(3.0, 1.5); scale = 2.0)
    ec = lower(ag)
    @test ec isa ErlangChain
    @test [s.rate for s in ec.stages] ≈
        [s.rate for s in lower(Gamma(3.0, 3.0)).stages]

    # shift = 0 is required: the default affine (scale = 1) is an identity
    # rescaling and still lowers.
    @test lower(affine(Exponential(1.0))).Q ≈ lower(Exponential(1.0)).Q
end

@testitem "Modified extension: Affine-shift is refused" begin
    using LoweredDistributions
    using ModifiedDistributions: affine
    using Distributions

    # A deterministic shift adds a fixed delay, which is not phase-type.
    d = affine(Exponential(2.0); scale = 1.0, shift = 1.0)
    @test_throws ArgumentError lower(d)
end

@testitem "Modified extension: Weighted lowers its inner delay" begin
    using LoweredDistributions
    using ModifiedDistributions: weight
    using Distributions

    # A likelihood weight scales the log density and leaves the delay itself
    # unchanged, so the lowering is the one of the inner delay.
    @test lower(weight(Exponential(2.0), 3.0)).Q ≈ lower(Exponential(2.0)).Q
    @test lower(weight(Exponential(2.0))).Q ≈ lower(Exponential(2.0)).Q
    pt = lower(weight(Gamma(3.0, 1.5), 2.0), PhaseType; phases = 5)
    @test size(pt.S, 1) == 5
end

@testitem "Modified extension: forward transforms are refused" begin
    using LoweredDistributions
    using ModifiedDistributions: thin, cumulative, series_transform
    using Distributions

    # thin would lower as a competing-risk split, but that needs a NoEvent
    # sink LoweredDistributions does not yet expose, so it is refused
    # (with an informative message) rather than dropping the competing risk.
    err = try
        lower(thin(Exponential(2.0), 0.3))
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("NoEvent", err.msg)

    # cumulative and a general series map have no rate-structure image.
    @test_throws ArgumentError lower(cumulative(Exponential(2.0)))
    @test_throws ArgumentError lower(
        series_transform(
            Exponential(2.0),
            s -> 2.0 .* s
        )
    )
end

@testitem "Modified extension: Modified lowers on an Exponential leaf" begin
    using LoweredDistributions
    using ModifiedDistributions: modify
    using Distributions

    # Log link (proportional hazards) on a constant hazard: h* = exp(effect)·λ,
    # so modify(Exponential(2), log 2) has rate 2·(1/2) = 1 -> Exponential(1).
    ml = modify(Exponential(2.0), log(2.0); link = log)
    @test lower(ml).Q ≈ lower(Exponential(1.0)).Q

    # Identity link (additive hazards): h* = λ + effect = 0.5 + 0.5 = 1, again
    # Exponential(1).
    mi = modify(Exponential(2.0), 0.5; link = identity)
    @test lower(mi).Q ≈ lower(Exponential(1.0)).Q
end

@testitem "Modified extension: Modified on a non-Exponential leaf is refused" begin
    using LoweredDistributions
    using ModifiedDistributions: modify
    using Distributions

    # Proportional/additive hazards are exact rate-scaling only for a constant
    # hazard, so a non-Exponential leaf is refused.
    @test_throws ArgumentError lower(modify(Gamma(2.0, 1.0), 0.3; link = log))
    @test_throws ArgumentError lower(
        modify(Gamma(2.0, 1.0), 0.3; link = identity)
    )
end

@testitem "Modified extension: PhaseType follows the same rules" begin
    using LoweredDistributions
    using ModifiedDistributions: affine, weight, thin, modify
    using Distributions

    # A shift or a thinning is refused under PhaseType too, rather than fitted
    # from the modifier's moments.
    @test_throws ArgumentError lower(
        affine(Exponential(2.0); shift = 1.0), PhaseType
    )
    @test_throws ArgumentError lower(thin(Exponential(2.0), 0.3), PhaseType)

    # What lowers, lowers to the same phase-type either way.
    pt = lower(affine(Exponential(2.0); scale = 3.0), PhaseType)
    @test pt isa PhaseType
    @test pt.S ≈ lower(Exponential(6.0), PhaseType).S
    ml = modify(Exponential(2.0), log(2.0); link = log)
    @test lower(ml, PhaseType).S ≈ lower(Exponential(1.0), PhaseType).S
end

@testitem "Modified extension: rescaling keeps each lowering's type" begin
    using LoweredDistributions
    using ModifiedDistributions: affine, modify, LogitLink
    using Distributions

    # A general phase-type is rescaled through its sub-generator.
    pt = lower(Gamma(0.5, 1.0), PhaseType)
    scaled = lower(affine(Gamma(0.5, 1.0); scale = 2.0), PhaseType)
    @test scaled.S ≈ pt.S ./ 2.0

    # A link that is neither log nor identity has no rate-structure image.
    @test_throws ArgumentError lower(
        modify(Exponential(2.0), 0.3; link = LogitLink)
    )
end

@testitem "Modified extension: PhaseType keywords reach the fit" begin
    using LoweredDistributions
    using ModifiedDistributions: affine, modify
    using Distributions

    # `phases` fixes the Erlang size and is not dropped by the bridge.
    a = lower(affine(Gamma(3.0, 1.5); scale = 2.0), PhaseType; phases = 5)
    @test size(a.S, 1) == 5
    m = lower(modify(Exponential(2.0), log(2.0); link = log), PhaseType; phases = 3)
    @test size(m.S, 1) == 3
    @test_throws ArgumentError lower(
        affine(Gamma(3.0, 1.5); scale = 2.0), PhaseType; phases = -1
    )

    # The refusals hold under PhaseType for every link and leaf.
    @test_throws ArgumentError lower(
        modify(Gamma(2.0, 1.0), 0.3; link = log), PhaseType
    )
    @test_throws ArgumentError lower(
        modify(Gamma(2.0, 1.0), 0.3; link = identity), PhaseType
    )
end

@testitem "Modified extension: gate, piecewise and defective effects are refused" begin
    using LoweredDistributions
    using ModifiedDistributions: gate, modify, piecewise_effect
    using Distributions

    # A time-varying (piecewise) effect has no time-homogeneous image.
    @test_throws ArgumentError lower(gate(Exponential(2.0), 1.0, 3.0))
    @test_throws ArgumentError lower(gate(Exponential(2.0), 1.0, 3.0), PhaseType)
    pe = piecewise_effect(; breaks = [1.0], multipliers = [0.5, 2.0])
    @test_throws ArgumentError lower(modify(Exponential(2.0), pe))

    # A negative additive effect that stops the hazard is a defective law.
    @test_throws ArgumentError lower(
        modify(Exponential(2.0), -1.0; link = identity)
    )
    @test_throws ArgumentError lower(
        modify(Exponential(2.0), -1.0; link = identity), PhaseType
    )
end
