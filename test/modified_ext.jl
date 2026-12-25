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

@testitem "Modified extension: Weighted is refused, naming the inner law" begin
    using LoweredDistributions
    using ModifiedDistributions: weight, get_dist
    using Distributions

    # The weight is part of what was declared, so lowering would drop it.
    w = weight(Exponential(2.0), 3.0)
    err = try
        lower(w)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("lower(get_dist(d))", err.msg)
    @test_throws ArgumentError lower(weight(Exponential(2.0)))
    @test_throws ArgumentError lower(
        weight(Gamma(3.0, 1.5), 2.0), PhaseType; phases = 5
    )

    # The inner law lowers as usual.
    @test lower(get_dist(w)).Q ≈ lower(Exponential(2.0)).Q
end

@testitem "Modified extension: thin lowers to a CTMC with a no-event sink" begin
    using LoweredDistributions
    using LoweredDistributions: absorption_probability, lowering_to_distribution
    using ModifiedDistributions: thin, cumulative, series_transform
    using Distributions

    # thin(d, p): probability p into the event chain, 1 - p into `:noevent`.
    m = lower(thin(Exponential(2.0), 0.3))
    @test m isa CTMC
    @test :noevent in m.states
    @test absorption_probability(m, :noevent) ≈ 0.7
    @test absorption_probability(m, :absorbed) ≈ 0.3
    @test sum(m.init) ≈ 1

    # A Gamma delay keeps its phases; thinning twice multiplies the factors.
    g = lower(thin(thin(Gamma(3.0, 1.5), 0.5), 0.4))
    @test absorption_probability(g, :absorbed) ≈ 0.2
    @test count(==(:noevent), g.states) == 1

    # The proper phase-type refuses a law that may never happen.
    @test_throws ArgumentError lower(thin(Exponential(2.0), 0.3), PhaseType)

    # The delay given occurrence reads back as a defective law.
    d = lowering_to_distribution(m)
    @test d isa LoweredDistributions.PhaseTypeDist
    @test d.occurrence ≈ 0.3
    @test cdf(d, 1.0e3) ≈ 0.3
    @test ccdf(d, 1.0e3) ≈ 0.7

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
    m = lower(
        modify(Exponential(2.0), log(2.0); link = log), PhaseType; phases = 3
    )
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

@testitem "Modified extension: a piecewise effect has no PhaseType form; defective effects are refused" begin
    using LoweredDistributions
    using ModifiedDistributions: gate, modify, piecewise_effect
    using Distributions

    # A time-varying (piecewise) effect has no time-homogeneous image, so it
    # lowers to a PiecewiseCTMC and refuses the PhaseType form.
    @test lower(gate(Exponential(2.0), 1.0, 3.0)) isa PiecewiseCTMC
    @test_throws ArgumentError lower(
        gate(Exponential(2.0), 1.0, 3.0), PhaseType
    )
    pe = piecewise_effect(; breaks = [1.0], multipliers = [0.5, 2.0])
    @test lower(modify(Exponential(2.0), pe)) isa PiecewiseCTMC
    @test_throws ArgumentError lower(modify(Exponential(2.0), pe), PhaseType)

    # A negative additive effect that stops the hazard is a defective law.
    @test_throws ArgumentError lower(
        modify(Exponential(2.0), -1.0; link = identity)
    )
    @test_throws ArgumentError lower(
        modify(Exponential(2.0), -1.0; link = identity), PhaseType
    )
end

@testitem "Modified extension: a piecewise hazard on an Exponential lowers to a PiecewiseCTMC" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: absorption_probability
    using ModifiedDistributions: modify, piecewise_effect, gate

    effect = piecewise_effect(;
        breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]
    )
    d = modify(Exponential(1.0), effect)
    m = lower(d)
    @test m isa PiecewiseCTMC
    @test m.multipliers == [1.0, 2.0, 0.5]
    for t in (0.5, 1.0, 2.0, 5.0)
        @test absorption_probability(m, :absorbed, t) ≈ cdf(d, t)
    end

    # A gate is a piecewise hazard that switches off: the mass left in the
    # transient state is the defective part.
    g = lower(gate(Exponential(2.0), 1.0, 4.0))
    @test g isa PiecewiseCTMC
    @test absorption_probability(g, :absorbed, 10.0) ≈
        cdf(gate(Exponential(2.0), 1.0, 4.0), 10.0)

    # Another base is refused, with the reason.
    effect2 = piecewise_effect(; breaks = [1.0], multipliers = [1.0, 2.0])
    w = modify(Gamma(2.0, 1.0), effect2)
    err = try
        lower(w)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("time scale", err.msg)
end

@testitem "shift_effect restarts a PiecewiseCTMC from a later time" begin
    using LoweredDistributions, ModifiedDistributions
    using LoweredDistributions: ctmc, transition_probability
    using LinearAlgebra: inv

    chain = ctmc(:a => (:b => 2.0), :b => (:done => 1.5))
    pw = PiecewiseCTMC(chain, [1.0, 2.5], [1.0, 3.0, 0.4])
    # Before the first change nothing is dropped; the breaks move earlier.
    early = ModifiedDistributions.shift_effect(pw, 0.4)
    @test early.breaks ≈ [0.6, 2.1]
    @test early.multipliers == [1.0, 3.0, 0.4]
    # A change at the origin is already in force.
    @test ModifiedDistributions.shift_effect(pw, 1.0).breaks ≈ [1.5]
    @test ModifiedDistributions.shift_effect(pw, 1.0).multipliers == [3.0, 0.4]
    # Changes before the origin are dropped, starting from the one in force.
    late = ModifiedDistributions.shift_effect(pw, 3.0)
    @test isempty(late.breaks)
    @test late.multipliers == [0.4]
    # Zero changes nothing.
    @test ModifiedDistributions.shift_effect(pw, 0.0) == pw
    # The shifted chain's transition probability over `t` is the original's
    # from `s` to `s + t`: P(0, s + t) = P(0, s) P(s, s + t).
    for s in (0.4, 1.0, 1.7, 3.0), t in (0.3, 1.2, 4.0)
        shifted = ModifiedDistributions.shift_effect(pw, s)
        expected = inv(transition_probability(pw, s)) *
            transition_probability(pw, s + t)
        @test transition_probability(shifted, t) ≈ expected atol = 1.0e-8
    end
    # An origin before zero would add changes the chain does not carry.
    @test_throws ArgumentError ModifiedDistributions.shift_effect(pw, -1.0)
    # The constructor itself still rejects a non-positive break.
    @test_throws ArgumentError PiecewiseCTMC(chain, [0.0], [1.0, 2.0])
end
