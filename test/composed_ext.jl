# ComposedDistributions × LoweredDistributions extension (hosted here, not in
# ComposedDistributions): the composer methods of `lower` build the
# phase-type / CTMC of a composed delay structure. The scalar composers lower
# to a phase-type whose absorption-time moments are checked against the
# composition (series adds means and variances, a mixture is the
# probability-weighted mixture, competing risks is the minimum). The vector
# composers lower to a joint CTMC whose generator is validated by the
# constructor and whose transition matrix is stochastic.

@testitem "Composed extension: scalar composers lower to phase-types" begin
    using LoweredDistributions
    using LoweredDistributions: lower, PhaseType
    using ComposedDistributions: sequential, resolve, compete
    using Distributions
    using LinearAlgebra

    # The extension loads once ComposedDistributions is present.
    @test Base.get_extension(
        LoweredDistributions,
        :LoweredDistributionsComposedDistributionsExt
    ) !== nothing

    # Phase-type absorption-time moments: m = (-S)^{-1} 1 is the expected time
    # in each phase, so the mean is α ⋅ m and the second moment is 2 α (-S)^{-2}
    # 1.
    function pt_moments(p::PhaseType)
        A = -Matrix(p.S)
        m1 = A \ ones(length(p.α))
        m2 = A \ m1
        mean = dot(p.α, m1)
        var = 2 * dot(p.α, m2) - mean^2
        return mean, var
    end

    # Sequential convolves the steps: means and variances add.
    seq = sequential(Exponential(2.0), Exponential(3.0))
    p = lower(seq)
    @test p isa PhaseType
    @test length(p.α) == 2
    @test isapprox(sum(p.α), 1; atol = 1.0e-8)
    mseq, vseq = pt_moments(p)
    @test isapprox(mseq, 2.0 + 3.0; atol = 1.0e-8)
    @test isapprox(vseq, 4.0 + 9.0; atol = 1.0e-8)

    # A multi-phase step (Erlang) convolved with an exponential.
    seq2 = sequential(Gamma(3.0, 1.5), Exponential(2.0))
    p2 = lower(seq2)
    @test length(p2.α) == 4
    m2, _ = pt_moments(p2)
    @test isapprox(m2, mean(Gamma(3.0, 1.5)) + 2.0; atol = 1.0e-6)

    # Resolve mixes the outcomes weighted by the branch probabilities.
    res = resolve(:a => (Exponential(2.0), 0.3), :b => (Exponential(5.0), 0.7))
    pr = lower(res)
    @test pr isa PhaseType
    @test isapprox(sum(pr.α), 1; atol = 1.0e-8)
    mr, _ = pt_moments(pr)
    @test isapprox(mr, 0.3 * 2.0 + 0.7 * 5.0; atol = 1.0e-8)

    # Compete races the causes: the minimum of two exponentials is exponential
    # with the summed rate, so the mean is 1 / (1/2 + 1/3) = 1.2.
    cmp = compete(:a => Exponential(2.0), :b => Exponential(3.0))
    pc = lower(cmp)
    @test pc isa PhaseType
    mc, vc = pt_moments(pc)
    @test isapprox(mc, 1 / (1 / 2 + 1 / 3); atol = 1.0e-8)
    @test isapprox(vc, (1 / (1 / 2 + 1 / 3))^2; atol = 1.0e-8)
end

@testitem "Composed extension: Shared is a transparent tie" begin
    using LoweredDistributions: lower, PhaseType, AbstractLowering
    using ComposedDistributions: sequential, shared
    using Distributions

    # A shared-parameter leaf lowers exactly as its wrapped distribution.
    d = Gamma(3.0, 1.0)
    tied = shared(:incubation, d)
    @test lower(tied) isa AbstractLowering
    @test typeof(lower(tied)) == typeof(lower(d))

    # A tie inside a chain leaves the series phase-type unchanged.
    plain = lower(sequential(Exponential(2.0), d))
    withtie = lower(sequential(Exponential(2.0), tied))
    @test plain.α ≈ withtie.α
    @test plain.S ≈ withtie.S
end

@testitem "Composed extension: vector composers lower to joint CTMCs" begin
    using LoweredDistributions: lower, CTMC, transition_probability
    using ComposedDistributions: parallel, choose
    using Distributions

    # Parallel runs branches jointly: the product state space of two
    # two-state branches (one phase plus one absorbing state each) has four
    # states, and the transition matrix is stochastic.
    par = parallel(Exponential(2.0), Exponential(3.0))
    mp = lower(par)
    @test mp isa CTMC
    @test length(mp.states) == 4
    P = transition_probability(mp, 1.5)
    @test all(isapprox.(sum(P; dims = 2), 1; atol = 1.0e-8))

    # Choose unions the alternatives block-diagonally: two two-state
    # alternatives give a four-state chain, again a valid generator.
    ch = choose(:fast => Exponential(1.0), :slow => Exponential(4.0))
    mc = lower(ch)
    @test mc isa CTMC
    @test length(mc.states) == 4
    Pc = transition_probability(mc, 2.0)
    @test all(isapprox.(sum(Pc; dims = 2), 1; atol = 1.0e-8))
end

@testitem "Composed extension: unsupported structures error clearly" begin
    using LoweredDistributions: PhaseType, lower
    using ComposedDistributions: resolve, sequential, parallel, NoEvent
    using Distributions

    # A split that may end with no event has no phase type, which is certain.
    res = resolve(:event => (Exponential(2.0), 0.4), :none => (NoEvent(), 0.6))
    @test_throws "may not happen" lower(res, PhaseType)
    @test_throws "may not happen" lower(
        sequential(:first => Exponential(1.0), :then => res), PhaseType
    )

    # A vector composer nested inside a scalar composition lowers to a
    # multi-absorbing CTMC that cannot fold into a phase-type.
    nested = sequential(
        Exponential(2.0),
        parallel(Exponential(1.0), Exponential(1.0))
    )
    @test_throws ArgumentError lower(nested)
end

@testitem "Composed extension: Compete lowers to a CTMC with one outcome per cause" begin
    using EpiAwareADTools: EpiAwareADTools
    using LoweredDistributions
    using LoweredDistributions: absorption_probability
    using ComposedDistributions: compete
    using Distributions

    # Two exponential causes: the race is won by the faster rate.
    d = compete(:fast => Exponential(1.0), :slow => Exponential(4.0))
    m = lower(d, CTMC)
    @test m isa CTMC
    @test :fast in m.states && :slow in m.states
    @test absorption_probability(m, :fast) ≈ 1.0 / (1.0 + 0.25)
    @test absorption_probability(m, :slow) ≈ 0.25 / (1.0 + 0.25)

    # The outcomes together are the time to the first exit, as in the
    # phase-type.
    pt = lower(d)
    for t in (0.3, 1.0, 3.0)
        total = absorption_probability(m, :fast, t) +
            absorption_probability(m, :slow, t)
        E = EpiAwareADTools.matrix_exp(pt.S .* t)
        @test total ≈ 1 - sum(transpose(pt.α) * E)
    end

    # Multi-phase causes race through their joint phases.
    g = compete(:a => Gamma(3.0, 1.0), :b => Exponential(2.0))
    mg = lower(g, CTMC)
    @test absorption_probability(mg, :a) + absorption_probability(mg, :b) ≈ 1
    @test 0 < absorption_probability(mg, :a) < 1
    # A hyperexponential cause needs the initial distribution over its phases.
    h = compete(:h => Gamma(0.5, 1.0), :e => Exponential(1.0))
    mh = lower(h, CTMC)
    @test sum(mh.init) ≈ 1
    @test absorption_probability(mh, :h) + absorption_probability(mh, :e) ≈ 1
end

@testitem "Composed extension: Resolve lowers to a CTMC with one outcome per branch" begin
    using EpiAwareADTools: EpiAwareADTools
    using LoweredDistributions
    using LoweredDistributions: absorption_probability
    using ComposedDistributions: resolve
    using Distributions

    d = resolve(:ok => (Gamma(2.0, 1.0), 0.7), :bad => (Exponential(3.0), 0.3))
    m = lower(d, CTMC)
    @test m isa CTMC
    @test absorption_probability(m, :ok) ≈ 0.7
    @test absorption_probability(m, :bad) ≈ 0.3
    @test sum(m.init) ≈ 1

    # The outcomes together match the mixture phase-type.
    pt = lower(d)
    for t in (0.5, 2.0)
        total = absorption_probability(m, :ok, t) +
            absorption_probability(m, :bad, t)
        E = EpiAwareADTools.matrix_exp(pt.S .* t)
        @test total ≈ 1 - sum(transpose(pt.α) * E)
    end
end

@testitem "Composed extension: a no-event branch becomes an absorbing outcome" begin
    using LoweredDistributions
    using LoweredDistributions: absorption_probability,
        lowering_to_distribution
    using ComposedDistributions: resolve, sequential, NoEvent
    using Distributions

    # A no-event branch is the `:noevent` state, as for a thinned delay.
    d = resolve(:event => (Exponential(2.0), 0.4), :none => (NoEvent(), 0.6))
    m = lower(d, CTMC)
    @test absorption_probability(m, :noevent) ≈ 0.6
    @test absorption_probability(m, :event) ≈ 0.4
    @test absorption_probability(m, :noevent, 0.0) ≈ 0.6
    @test absorption_probability(m, :event, 1.0e3) ≈ 0.4

    # The law of the time to the event, from the split and from a chain that
    # ends in it.
    law = lowering_to_distribution(m)
    @test ccdf(law, 3.0) ≈ 1 - 0.4 * cdf(Exponential(2.0), 3.0)
    @test ccdf(lowering_to_distribution(lower(d)), 3.0) ≈ ccdf(law, 3.0)
    first_step = Exponential(3.0)
    chain = lower(sequential(:a => first_step, :b => d), CTMC)
    total = sequential(:a => first_step, :b => Exponential(2.0))
    @test ccdf(lowering_to_distribution(chain), 4.0) ≈
        1 - 0.4 * cdf(lowering_to_distribution(lower(total)), 4.0)

    # An event with no chance leaves everything in `:noevent`.
    no_chance = resolve(
        :event => (Exponential(2.0), 0.0), :none => (NoEvent(), 1.0)
    )
    for m in (lower(no_chance), lower(no_chance, CTMC))
        @test absorption_probability(m, :noevent) == 1
    end

    # Two ways for nothing to happen share the state.
    two = resolve(
        :event => (Exponential(2.0), 0.4), :lost => (NoEvent(), 0.35),
        :well => (NoEvent(), 0.25)
    )
    @test absorption_probability(lower(two, CTMC), :noevent) ≈ 0.6
    never = resolve(:lost => (NoEvent(), 0.4), :well => (NoEvent(), 0.6))
    @test_throws "no delay to lower" lower(never)
end

@testitem "Composed extension: Uncertain and Varying leaves are refused" begin
    using LoweredDistributions
    using ComposedDistributions: uncertain, varying, sequential, compete
    using Distributions

    # An uncertain leaf would lower at its template values and ignore the
    # parameter distributions, so it is refused, alone and inside a tree.
    u = uncertain(Gamma(2.0, 1.0); alpha = LogNormal(log(2.0), 0.2))
    @test_throws ArgumentError lower(u)
    @test_throws ArgumentError lower(u, PhaseType)
    @test_throws ArgumentError lower(sequential(u, Exponential(2.0)))

    # A varying leaf depends on a covariate context.
    v = varying(t -> Gamma(2.0, 1.0 + 0.1 * t); covariate = :time)
    @test_throws ArgumentError lower(v)
    @test_throws ArgumentError lower(v, PhaseType)
    @test_throws ArgumentError lower(sequential(Exponential(2.0), v))

    # A tree holding one is refused under PhaseType as well, rather than
    # moment-matched at the template values.
    @test_throws ArgumentError lower(
        sequential(u, Exponential(2.0)), PhaseType; phases = 3
    )
    @test_throws ArgumentError lower(
        compete(:a => Exponential(1.0), :b => u), PhaseType
    )
    @test_throws ArgumentError lower(sequential(Exponential(2.0), v), PhaseType)
end

@testitem "A Sequential with a thinned leaf lowers to a CTMC with a shared sink" begin
    using LoweredDistributions, Distributions, ComposedDistributions
    using LoweredDistributions: absorption_probability, lowering_to_distribution
    using ModifiedDistributions: thin

    # A plain sequential is unchanged: a phase type with no sink.
    @test lower(sequential(Exponential(2.0), Gamma(2.0, 1.0))) isa PhaseType

    # A thinned first step: the event happens with probability 0.8.
    m = lower(sequential(thin(Exponential(2.0), 0.8), Gamma(2.0, 1.0)))
    @test m isa CTMC
    @test absorption_probability(m, :noevent) ≈ 0.2
    d = lowering_to_distribution(m)
    @test d.occurrence ≈ 0.8
    @test mean(d) ≈ 2.0 + 2.0

    # A thinned later step, and two thinned steps multiply.
    m2 = lower(sequential(Exponential(2.0), thin(Gamma(2.0, 1.0), 0.5)))
    @test absorption_probability(m2, :noevent) ≈ 0.5
    @test mean(lowering_to_distribution(m2)) ≈ 2.0 + 2.0
    m3 = lower(
        sequential(thin(Exponential(2.0), 0.8), thin(Gamma(2.0, 1.0), 0.5))
    )
    @test absorption_probability(m3, :noevent) ≈ 0.6
    @test absorption_probability(m3, :absorbed) ≈ 0.4

    # The event time is the plain convolution given that it happens.
    plain_chain = lower(sequential(Exponential(2.0), Gamma(2.0, 1.0)))
    plain = lowering_to_distribution(plain_chain)
    d3 = lowering_to_distribution(m3)
    for t in (0.5, 2.0, 8.0)
        @test cdf(d3, t) ≈ 0.4 * cdf(plain, t)
    end
end

@testitem "lower(tree, PhaseType) refuses a tree holding a thinned leaf" begin
    using LoweredDistributions, Distributions, ComposedDistributions
    using LoweredDistributions: state_index, absorption_probability
    using ModifiedDistributions: thin

    d = sequential(thin(Exponential(2.0), 0.8), Gamma(2.0, 1.0))
    err = try
        lower(d, PhaseType)
        nothing
    catch e
        e
    end
    @test err isa ArgumentError
    @test occursin("lower(tree, CTMC)", err.msg)
    @test_throws ArgumentError lower(sequential(Gamma(2.0, 1.0), d), PhaseType)

    # `lower(tree, CTMC)` keeps the missing probability in a `:noevent` sink.
    m = lower(d, CTMC)
    @test m isa CTMC
    @test absorption_probability(m, :noevent) ≈ 0.2

    # A tree with no thinned leaf is unchanged under both forms.
    plain = sequential(Exponential(2.0), Gamma(2.0, 1.0))
    @test lower(plain, PhaseType) isa PhaseType
    @test lower(plain, CTMC) isa CTMC
    @test state_index(lower(plain, CTMC), :noevent) === nothing
end

@testitem "Composed extension: an outcome can be named like a phase" begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using LoweredDistributions: absorption_probability

    split = resolve(:x => (Gamma(2.0, 1.5), 0.3), :x_1 => Exponential(3.0))
    m = lower(split, CTMC)
    @test allunique(m.states)
    @test absorption_probability(m, :x_1) ≈ 0.7
    race = compete(:p1_1 => Exponential(1.0), :other => Exponential(3.0))
    @test absorption_probability(lower(race, CTMC), :p1_1) ≈ 0.75
end

@testitem "Composed extension: a chain into a race or split keeps its outcomes" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: absorption_probability
    using ComposedDistributions: sequential, compete, resolve

    # Onset, then death or recovery: the outcomes are absorbing states.
    race = compete(:death => Exponential(10.0), :recover => Exponential(5.0))
    m = lower(sequential(:onset => Exponential(2.0), :outcome => race), CTMC)
    @test :death in m.states && :recover in m.states
    @test :onset_1 in m.states
    @test absorption_probability(m, :death) ≈ 1 / 3
    # Death by day 6 needs onset first: the race on its own after a delay.
    alone = lower(race, CTMC)
    @test absorption_probability(m, :death, 6.0) <
        absorption_probability(alone, :death, 6.0)

    split = resolve(
        :death => (Exponential(10.0), 0.2), :recover => (Exponential(5.0), 0.8)
    )
    m2 = lower(sequential(:onset => Gamma(2.0, 1.0), :outcome => split), CTMC)
    @test (:onset_1, :onset_2) == m2.states[1:2]
    @test absorption_probability(m2, :death) ≈ 0.2
    @test absorption_probability(m2, :recover) ≈ 0.8
end

@testitem "Composed extension: a chain's states are named after its steps" begin
    using LoweredDistributions, Distributions, ComposedDistributions
    using LoweredDistributions: absorption_probability,
        lowering_to_distribution, transition_probability, state_index
    using ModifiedDistributions: thin

    chain = sequential(
        :onset => thin(Exponential(2.0), 0.8), :admit => Gamma(2.0, 1.0),
        :death => Exponential(1.0)
    )
    m = lower(chain, CTMC)
    @test m.states == (:onset_1, :admit_1, :admit_2, :death_1, :death, :noevent)
    @test absorption_probability(m, :noevent) ≈ 0.2
    @test absorption_probability(m, :death) ≈ 0.8
    @test mean(lowering_to_distribution(m)) ≈ 2.0 + 2.0 + 1.0

    # Onset has happened once the chain has left the onset phase.
    t = 3.0
    P = m.init' * transition_probability(m, t)
    in_onset = P[state_index(m, :onset_1)]
    never = P[state_index(m, :noevent)]
    @test 1 - in_onset - never ≈ 0.8 * cdf(Exponential(2.0), t)
end

@testitem "Composed extension: parallel and selector nodes take the CTMC target" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: absorption_probability
    using ComposedDistributions: parallel, choose, sequential

    p = parallel(:a => Exponential(1.0), :b => Gamma(2.0, 1.0))
    @test lower(p, CTMC).states == lower(p).states
    # A chain into a parallel node keeps the joint states.
    m = lower(sequential(:onset => Exponential(2.0), :after => p), CTMC)
    @test m.states == (:onset_1, lower(p).states...)
    @test absorption_probability(m, :a__b) ≈ 1
    ch = choose(:fast => Exponential(1.0), :slow => Exponential(4.0))
    @test lower(ch, CTMC).Q == lower(ch).Q
end

@testitem "Composed extension: branches side by side keep their outcomes" begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using LoweredDistributions: transition_probability

    first_step, death, discharge = Exponential(2.0), Gamma(2.0, 4.0),
        Gamma(3.0, 3.0)
    outcome = resolve(:death => (death, 0.12), :discharge => discharge)
    path = sequential(:onset_admit => first_step, :admit_outcome => outcome)
    report = Exponential(1.5)
    joint = lower(parallel(:path => path, :onset_report => report))
    alone = lower(path, CTMC)
    # The chance at `t` that the states include `name`.
    function at(m, name, t)
        P = m.init' * transition_probability(m, t)
        return sum(
            P[i] for (i, s) in pairs(m.states)
                if name in split(string(s), "__")
        )
    end
    for t in (1.0, 6.0, 40.0)
        for name in ("death", "discharge", "onset_admit_1")
            @test at(joint, "path_" * name, t) ≈ at(alone, name, t)
        end
        @test at(joint, "onset_report", t) ≈ cdf(report, t)
    end

    race = compete(:x => Exponential(1.0), :y => Exponential(3.0))
    @test lower(choose(:a => race, :b => report)).states ==
        (:a_p1_1, :a_x, :a_y, :b_1, :b)
end

# Enzyme's reverse mode cannot compile the slice on Julia 1.12, so the gradient
# scenarios use `absorption_probability`.
@testitem "Composed extension: a column of the transition matrix" begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using LoweredDistributions: absorption_probability, state_index,
        transition_probability
    using ForwardDiff: ForwardDiff

    function chain(p)
        outcome = resolve(:a => (Exponential(1.5), p), :b => Gamma(2.0, 1.0))
        return lower(parallel(:x => outcome, :y => Exponential(3.0)))
    end
    function by_slice(p)
        m = chain(p)
        k = state_index(m, :x_b__y)
        return sum(m.init .* transition_probability(m, 2.0)[:, k])
    end
    by_name(p) = absorption_probability(chain(p), :x_b__y, 2.0)
    @test by_slice(0.3) ≈ by_name(0.3)
    @test ForwardDiff.derivative(by_slice, 0.3) ≈
        ForwardDiff.derivative(by_name, 0.3)
end

@testitem "Composed extension: a race whose causes may not happen" begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using LoweredDistributions: absorption_probability, state_index,
        lowering_to_distribution
    using ModifiedDistributions: thin

    a, b = 0.7, 0.3
    A, B = Exponential(1 / a), Exponential(1 / b)
    # `x` wins outright when `y` never happens, and else in proportion to its
    # rate.
    for p in (0.0, 0.4, 1.0), q in (0.0, 0.5, 1.0)
        m = lower(compete(:x => thin(A, p), :y => thin(B, q)), CTMC)
        @test absorption_probability(m, :x) ≈
            p * (1 - q) + p * q * a / (a + b)
        @test absorption_probability(m, :noevent) ≈ (1 - p) * (1 - q)
    end
    one = compete(:x => thin(A, 0.4), :y => B)
    @test state_index(lower(one, CTMC), :noevent) === nothing
    @test lower(one) isa PhaseType
    law = lowering_to_distribution(lower(one))
    both = compete(:x => thin(A, 0.4), :y => thin(B, 0.5))
    total = lowering_to_distribution(lower(both))
    for t in (0.3, 2.0, 9.0)
        @test ccdf(law, t) ≈ (1 - 0.4 * cdf(A, t)) * ccdf(B, t)
        @test ccdf(total, t) ≈
            (1 - 0.4 * cdf(A, t)) * (1 - 0.5 * cdf(B, t))
    end
end

@testitem "Composed extension: splits and parallels of any branches" begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using LoweredDistributions: absorption_probability, state_index,
        transition_probability
    using ModifiedDistributions: thin

    A, B, C = Exponential(1.0), Gamma(2, 1.5), Exponential(3.0)
    at(m, s, t) = sum(
        m.init .* transition_probability(m, t)[:, state_index(m, s)]
    )
    pair = parallel(:p => A, :q => B)
    for w in (0.0, 0.3, 1.0), t in (0.5, 4.0)
        m = lower(resolve(:x => (pair, w), :y => C), CTMC)
        @test at(m, :x_p__q, t) ≈ w * cdf(A, t) * cdf(B, t)
        @test at(m, :y, t) ≈ (1 - w) * cdf(C, t)
        m = lower(resolve(:x => (thin(B, w), 0.3), :y => C), CTMC)
        @test absorption_probability(m, :x, t) ≈ 0.3 * w * cdf(B, t)
        @test absorption_probability(m, :y, t) ≈ 0.7 * cdf(C, t)
        # The event of a later step may have no chance of happening.
        fork = resolve(:x => (B, w), :none => no_event())
        m = lower(sequential(:a_b => Gamma(1, 1.5), :b_e => fork), CTMC)
        @test absorption_probability(m, :x, t) ≈
            w * cdf(Gamma(3, 1.5), t) atol = 1.0e-12
    end
    m = lower(resolve(:x => (pair, 0.3), :none => no_event()), CTMC)
    @test last(m.init) ≈ 0.7
    m = lower(parallel(:x => thin(B, 0.4), :y => pair), CTMC)
    @test at(m, :x__y_p__q, 2.0) ≈
        0.4 * cdf(B, 2.0)^2 * cdf(A, 2.0)
    @test at(m, :x_noevent__y_p__q, 2.0) ≈
        0.6 * cdf(B, 2.0) * cdf(A, 2.0)
    @test_throws "nothing can follow it" lower(
        sequential(:a_b => pair, :b_c => C), CTMC
    )
end

@testitem "Composed extension: errors give the reason a tree is refused" begin
    using LoweredDistributions, ComposedDistributions, Distributions

    G, E = Gamma(2.0, 1.5), Exponential(2.0)
    tree = sequential(:a_b => G, :b_c => E)
    seen = truncated(tree; on = :b)
    trees = truncated(branching(Poisson(2.0), G); on = :birth, upper = 9.0)
    for d in (seen, trees)
        @test_throws "cannot lower a truncated tree" lower(d)
        @test_throws "cannot lower a truncated tree" lower(d, CTMC)
    end
    chance = resolve(:x => (G, age -> 0.3), :y => E; covariate = :age)
    @test_throws "before the covariate is known" lower(chance, CTMC)
    @test_throws "before the covariate is known" lower(
        sequential(:a_b => chance, :b_c => E)
    )
    @test_throws "use `lower(x)`" lower(branching(Poisson(2.0), G), CTMC)
end

@testitem "Composed extension: a step whose rates change is refused" begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using ModifiedDistributions: gate

    stepped = gate(Exponential(2.0), 1.0, 3.0)
    @test_throws "change with the time since its own start" lower(
        sequential(:a_b => stepped, :b_c => Exponential(1.0))
    )
end

@testitem "Composed extension: a branching process as an ODE" begin
    using LoweredDistributions, ComposedDistributions, Distributions
    using LoweredDistributions: ode_problem, state_index, jump_problem
    using OrdinaryDiffEqTsit5, SciMLBase, JumpProcesses

    at(b, s, t) = solve(
        ode_problem(lower(b), (0.0, t)), Tsit5(); abstol = 1.0e-10,
        reltol = 1.0e-10
    ).u[end][state_index(lower(b), s)]

    # Exponential births at rate `β` for each potential child: the expected
    # births `B` follow the renewal equation, solved here in closed form.
    R, β = 1.6, 0.25
    b = branching(Poisson(R), Exponential(1 / β))
    births(t) = R / (R - 1) * (exp(β * (R - 1) * t) - 1)
    @test at(b, :birth, 7.0) ≈ births(7.0)
    @test ode_problem(b, (0.0, 7.0)).u0 == lower(b).start
    @test at(
        branching(Poisson(R), Exponential(4.0); seeds = [0.0, 0.0]),
        :birth, 7.0
    ) ≈ 2 * births(7.0)

    # A blocked child, and a course followed from each birth.
    γ, δ = 0.1, 0.5
    race = compete(
        :birth => Exponential(1 / β), :blocked => Exponential(1 / γ)
    )
    m = lower(branching(Poisson(R), Exponential(1 / δ), race))
    @test m.chain.states ==
        (:child_p1_1, :birth, :blocked, :course_1, :course)
    process = branching(Poisson(R), Exponential(1 / δ), race)
    r = β * (R - 1) - γ
    @test at(process, :birth, 5.0) ≈ R * β * (exp(r * 5) - 1) / r
    @test at(process, :blocked, 5.0) ≈ R * γ * (exp(r * 5) - 1) / r
    # Those born at time `s` have reached the event by `t` with the chance
    # `1 - exp(-δ (t - s))`.
    course = 1 - exp(-5δ) + R * β * sum(1:200_000) do i
        s = 5 * (i - 0.5) / 200_000
        exp(r * s) * (1 - exp(-δ * (5 - s))) * 5 / 200_000
    end
    @test at(process, :course, 5.0) ≈ course rtol = 1.0e-7

    # Ancestors that arrive at a constant rate, with no births of their own.
    alone = branching(Poisson(0.0), Exponential(1.0); seeds = Exponential(2.0))
    @test at(alone, :seeds, 6.0) ≈ 3
    many = branching(Poisson(R), Exponential(1 / β); seeds = Exponential(2.0))
    s = β * (R - 1)
    @test at(many, :birth, 6.0) ≈
        0.5 * R / (R - 1) * ((exp(6s) - 1) / s - 6)

    # Births and events that may never happen.
    maybe(d, p) = resolve(:birth => (d, p), :none => no_event())
    thinned = branching(
        Poisson(2R), maybe(Exponential(1 / β), 0.5);
        seeds = [0.0]
    )
    @test at(thinned, :birth, 7.0) ≈ births(7.0)
    @test at(thinned, :child_noevent, 7.0) ≈ R * (1 + births(7.0))

    @test_throws "cannot be part of it" lower(
        branching(Poisson(R), Exponential(4.0); seeds = [0.0, 1.0])
    )
    reads = varying(t -> Exponential(t + 1.0); covariate = :parent_course)
    @test_throws "reads its parent's course" lower(
        branching(
            Poisson(R), Exponential(4.0),
            compete(:birth => Exponential(4.0), :blocked => reads)
        )
    )
    @test_throws "`:birth` outcome" lower(
        branching(
            Poisson(R), compete(:a => Exponential(1.0), :b => Exponential())
        )
    )
    @test_throws "expected numbers only" jump_problem(m, (0.0, 1.0))
end

@testitem "Composed extension: a step that does not happen comes after the others" begin
    using LoweredDistributions, Distributions, ComposedDistributions
    using ComposedDistributions: NoEvent
    using LoweredDistributions: lowering_to_distribution, transition_probability
    using ModifiedDistributions: thin

    a, b, c = Gamma(2.0, 1.0), Gamma(2.0, 2.0), Gamma(3.0, 1.5)
    total(ds...) = lowering_to_distribution(lower(sequential(ds...)))
    # Who is in the states that `f` picks, by name, at time `t`.
    function share(f, m, t)
        now = vec(m.init' * transition_probability(m, t))
        return sum(now[i] for i in eachindex(now) if f(string(m.states[i])))
    end
    in_step(name) = s -> startswith(s, name * "_")
    times = (0.0, 0.5, 3.0, 9.0, 40.0)

    # One in ten goes to hospital, but everyone is latent and then ill.
    outcome = resolve(:hospital => (c, 0.1), :home => NoEvent())
    course = sequential(:latent => a, :ill => b, :out => outcome)
    m = lower(course, CTMC)
    for t in times
        ill = cdf(a, t) - cdf(total(a, b), t)
        @test share(in_step("latent"), m, t) ≈ ccdf(a, t) atol = 1.0e-12
        @test share(in_step("ill"), m, t) ≈ ill atol = 1.0e-12
        went, stayed = 0.1 * cdf(total(a, b, c), t), 0.9 * cdf(total(a, b), t)
        @test share(==("hospital"), m, t) ≈ went atol = 1.0e-12
        @test share(==("noevent"), m, t) ≈ stayed atol = 1.0e-12
    end

    # The time to the event, wherever it is that a step may not happen.
    may(d, p) = thin(d, p)
    trees = (
        course => t -> 0.1 * cdf(total(a, b, c), t),
        sequential(:a => a, :b => may(b, 0.3), :c => c) =>
            t -> 0.3 * cdf(total(a, b, c), t),
        sequential(:a => may(a, 0.6), :b => may(b, 0.3), :c => may(c, 0.5)) =>
            t -> 0.09 * cdf(total(a, b, c), t),
        compete(:x => sequential(:a => a, :b => may(b, 0.3)), :y => c) =>
            t -> 1 - (1 - 0.3 * cdf(total(a, b), t)) * ccdf(c, t),
        resolve(:x => (sequential(:a => a, :b => may(b, 0.3)), 0.4), :y => c) =>
            t -> 0.12 * cdf(total(a, b), t) + 0.6 * cdf(c, t),
        sequential(
            :a => a, :r => compete(:x => may(b, 0.3), :y => may(c, 0.4))
        ) => nothing,
    )
    for (tree, by) in trees
        plain, named = lower(tree), lower(tree, CTMC)
        @test plain isa PhaseType || plain.states[end] === :noevent
        starts = named.init[collect(named.states .=== :noevent)]
        # Only a first step that may not happen leaves people out at the start.
        @test all(iszero, starts) == (tree !== trees[3][1])
        by === nothing && continue
        law = lowering_to_distribution(plain)
        ended = named.states[
            [
                i for i in eachindex(named.states)
                    if iszero(named.Q[i, i]) && named.states[i] !== :noevent
            ],
        ]
        for t in times
            @test cdf(law, t) ≈ by(t) atol = 1.0e-12
            there = share(s -> Symbol(s) in ended, named, t)
            @test there ≈ by(t) atol = 1.0e-12
        end
    end

    # Both causes of a race can fail: the first of two that may happen.
    t = 6.0
    race = trees[end][1]
    waits(d, p) = 1 - p * cdf(d, t)
    alone = lowering_to_distribution(lower(race.components[2]))
    @test cdf(alone, t) ≈ 1 - waits(b, 0.3) * waits(c, 0.4)
end
