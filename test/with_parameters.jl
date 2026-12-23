@testitem "parameters/with_parameters round-trip is the identity" begin
    using LoweredDistributions, Distributions
    using ComposedDistributions: reconstruct, flat_dimension
    using LoweredDistributions: with_parameters, parameters, ctmc

    # with_parameters(l, parameters(l)) == l for every lowered type, via the
    # NamedTuple read-back and via the flat AbstractVector primitive.
    erlang = lower(Gamma(3.0, 1.5))
    coxian = Coxian([1.0, 2.0, 3.0], [1.0, 1.0, 0.0])
    pt = lower(Gamma(0.5, 1.0), PhaseType)
    ct = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))

    for l in (erlang, coxian, pt, ct)
        @test with_parameters(l, parameters(l)) == l
    end

    # Flat-vector round-trip in each type's canonical order.
    @test reconstruct(erlang, parameters(erlang).rates) == erlang
    @test reconstruct(coxian, parameters(coxian).rates) == coxian
    @test reconstruct(ct, parameters(ct).rates) == ct
    @test reconstruct(pt, vcat(pt.α, vec(pt.S))) == pt
    @test flat_dimension(erlang) == 1
    @test flat_dimension(coxian) == 3
    @test flat_dimension(ct) == 3
    @test flat_dimension(pt) == length(pt.α) + length(pt.S)
end

@testitem "with_parameters preserves structure and sets new parameters" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: with_parameters, parameters, ctmc

    # ErlangChain: the stage count and names are structure; only the rate moves.
    e = lower(Gamma(3.0, 1.5))
    e2 = with_parameters(e, (; rates = [0.4]))
    @test length(e2.stages) == length(e.stages)
    @test e2.stages[1].stages == e.stages[1].stages   # phase count fixed
    @test e2.stages[1].name == e.stages[1].name
    @test e2.stages[1].rate == 0.4
    @test parameters(e2).rates == [0.4]

    # CTMC: editing an existing transition keeps the state set and topology.
    ct = ctmc(:well => (:ill => 0.2), :ill => (:well => 0.3, :dead => 0.1))
    # The rates are in a->b, b->a, b->c order.
    ct2 = with_parameters(ct, (; rates = [0.5, 0.6, 0.7]))
    @test ct2.states == ct.states
    @test parameters(ct2).rates == [0.5, 0.6, 0.7]
    @test ct2.Q[1, 2] == 0.5
    @test ct2.Q[2, 1] == 0.6
    @test ct2.Q[2, 3] == 0.7
    @test ct2.Q[1, 1] == -0.5                          # diagonal recomputed
    # An absent edge stays absent.
    @test ct2.Q[1, 3] == 0.0
end

@testitem "with_parameters carries the parameter element type" begin
    using LoweredDistributions, Distributions
    using ComposedDistributions: reconstruct, flat_dimension
    using LoweredDistributions: with_parameters, parameters, ctmc

    # A Float32 rate vector rebuilds a Float32-carrying object (the property
    # that
    # lets an AD dual through — differentiating through `with_parameters` is
    # covered in the AD suite).
    e = reconstruct(lower(Gamma(3.0, 1.0)), Float32[0.5])
    @test e.stages[1].rate isa Float32
    @test PhaseType(e).S isa AbstractMatrix{Float32}

    base = ctmc(:a => (:b => 1.0), :b => (:a => 1.0))
    ct = reconstruct(base, Float32[2.0, 3.0])
    @test eltype(ct.Q) === Float32
end

@testitem "with_parameters is type-stable and infers the concrete type" begin
    using LoweredDistributions, Distributions, Test
    using ComposedDistributions: reconstruct, flat_dimension
    using LoweredDistributions: with_parameters, parameters, ctmc

    e = lower(Gamma(3.0, 1.0))
    @test (@inferred reconstruct(e, [0.5])) isa ErlangChain
    pt = lower(Gamma(0.5, 1.0), PhaseType)
    @test (@inferred reconstruct(pt, vcat(pt.α, vec(pt.S)))) isa PhaseType
    ct = ctmc(:a => (:b => 1.0), :b => (:a => 1.0))
    @test (@inferred reconstruct(ct, [2.0, 3.0])) isa CTMC
end

@testitem "with_parameters rejects the wrong number of parameters" begin
    using LoweredDistributions, Distributions
    using ComposedDistributions: reconstruct, flat_dimension
    using LoweredDistributions: with_parameters, parameters, ctmc

    @test_throws ArgumentError reconstruct(
        lower(Gamma(3.0, 1.0)), [0.5, 0.6]
    )
    ct = ctmc(:a => (:b => 1.0), :b => (:a => 1.0))
    # Too many rates: a new transition is a structural change, not a rebuild.
    @test_throws ArgumentError reconstruct(ct, [1.0, 2.0, 3.0])
    pt = lower(Gamma(0.5, 1.0), PhaseType)
    @test_throws ArgumentError reconstruct(pt, [1.0])
    # One rate per phase; the continue/absorb probs are structure, not input.
    coxian = Coxian([1.0, 2.0], [1.0, 0.0])
    @test_throws ArgumentError reconstruct(coxian, [0.5])
end

@testitem "with_parameters/parameters refuse a lowering with no rule" begin
    using LoweredDistributions, Test
    using LoweredDistributions: with_parameters, parameters
    using LoweredDistributions: AbstractLowering

    # A lowering this package defines no rebuild for. Both verbs must say so
    # plainly rather than guess at a structure they do not know — the contract
    # a new lowering type has to satisfy before it can be `with_parameters`d.
    struct UnruledLowering <: AbstractLowering end

    l = UnruledLowering()
    @test_throws ArgumentError with_parameters(l, (; rates = [1.0]))
    @test_throws ArgumentError parameters(l)
end

@testitem "with_parameters differentiates through on ForwardDiff (per lowered type)" begin
    using EpiAwareADTools: EpiAwareADTools
    using LoweredDistributions, Distributions, ForwardDiff, LinearAlgebra
    using ComposedDistributions: reconstruct, flat_dimension
    using LoweredDistributions: with_parameters, parameters, ctmc
    using LoweredDistributions: transition_probability

    # Structure fixed outside the differentiated closure; only the continuous
    # parameters carry the dual (the AD suite covers Enzyme forward/reverse and
    # the rest — this is a cheap main-suite guard).
    function surv(pt, t)
        E = EpiAwareADTools.matrix_exp(pt.S .* t)
        return sum(transpose(pt.α) * E)
    end

    e = lower(Gamma(3.0, 1.0))
    g_erlang = ForwardDiff.derivative(
        θ -> surv(PhaseType(reconstruct(e, [exp(θ)])), 5.0), log(0.7)
    )
    @test isfinite(g_erlang) && g_erlang != 0

    ct = ctmc(:a => (:b => 1.0), :b => (:a => 1.0, :c => 1.0))
    g_ctmc = ForwardDiff.gradient(
        θ -> transition_probability(reconstruct(ct, exp.(θ)), 2.0)[1, 3],
        log.([1.0, 1.0, 1.0])
    )
    @test all(isfinite, g_ctmc) && any(!=(0), g_ctmc)

    pt = lower(Gamma(0.5, 1.0), PhaseType)
    g_pt = ForwardDiff.derivative(0.0) do θ
        surv(reconstruct(pt, vcat(pt.α, vec(pt.S) .* exp(θ))), 5.0)
    end
    @test isfinite(g_pt) && g_pt != 0
end

@testitem "parameters and with_parameters round-trip a PhaseTypeDist" begin
    using LoweredDistributions
    using ComposedDistributions: reconstruct, flat_dimension
    using LoweredDistributions: lowering_to_distribution

    pt = PhaseType([0.6, 0.4], [-3.0 1.0; 0.5 -2.0])
    d = lowering_to_distribution(pt)
    p = LoweredDistributions.parameters(d)
    @test p == LoweredDistributions.parameters(pt)
    d2 = LoweredDistributions.with_parameters(d, p)
    @test d2.pt == pt
    @test d2.occurrence == d.occurrence
    x = vcat(pt.α, vec(pt.S))
    @test reconstruct(d, x).pt == pt
    @test flat_dimension(d) == length(x)
    d3 = reconstruct(d, vcat([0.5, 0.5], vec(pt.S)))
    @test d3.pt.α == [0.5, 0.5]
end

@testitem "the duplicate spellings are gone" begin
    using LoweredDistributions

    @test !isdefined(LoweredDistributions, :phase_type)
    @test_throws MethodError CTMC((:a, :b), [-1.0 1.0; 0.0 0.0])
    pt = PhaseType([1.0], reshape([-1.0], 1, 1))
    @test_throws MethodError PhaseTypeDist(pt)
    @test PhaseTypeDist(pt, 1.0) isa PhaseTypeDist
end

@testitem "reconstruct round-trips a PiecewiseCTMC in [rates; multipliers] order" begin
    using LoweredDistributions
    using LoweredDistributions: ctmc, parameters, with_parameters, _flat
    using ComposedDistributions: reconstruct, flat_dimension

    base = ctmc(:on => (:done => 1.0))
    m = PiecewiseCTMC(base, [1.0, 2.5], [1.0, 2.0, 0.5])
    @test flat_dimension(m) == 4
    @test reconstruct(m, [1.0, 1.0, 2.0, 0.5]) == m
    m2 = reconstruct(m, [3.0, 1.5, 2.0, 0.25])
    @test parameters(m2) == (; rates = [3.0], multipliers = [1.5, 2.0, 0.25])
    @test with_parameters(m, parameters(m)) == m
    @test_throws ArgumentError reconstruct(m, [1.0, 2.0])
end

@testitem "a rate set to zero can be set again" begin
    using LoweredDistributions, Distributions
    using LoweredDistributions: ctmc, parameters, with_parameters

    m = ctmc(:a => (:b => 0.5, :c => 1.0))
    off = with_parameters(m, (rates = [0.0, 1.0],))
    @test parameters(off).rates == [0.0, 1.0]
    @test with_parameters(off, (rates = [0.5, 1.0],)) == m

    # A stage that is never left is no delay.
    for rate in (0.0, -1.0, NaN)
        @test_throws "must be positive" with_parameters(
            lower(Gamma(3.0, 1.0)), (rates = [rate],)
        )
    end
end
