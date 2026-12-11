@testitem "duck-typed delay lowers across core entry points" begin
    using LoweredDistributions, Distributions, ForwardDiff, Statistics, Test
    import LoweredDistributions: AbstractChainTrick

    struct _DuckDelay{M, V}
        m::M
        v::V
    end
    Statistics.mean(d::_DuckDelay) = d.m
    Statistics.var(d::_DuckDelay) = d.v

    # Under-dispersed (c² = 1/3 <= 1): matches Gamma(3.0, 1.0) on every path.
    under = _DuckDelay(3.0, 3.0)
    ref_under = Gamma(3.0, 1.0)

    @test !(under isa Distribution)
    @test lower(under) isa ErlangChain
    @test lower(under) == lower(ref_under)
    @test phase_type(under) == phase_type(ref_under)
    @test compartment_stages(under; moment_match = true) ==
        compartment_stages(ref_under; moment_match = true)
    @test ErlangChain(under; moment_match = true) ==
        ErlangChain(ref_under; moment_match = true)
    @test_throws ArgumentError compartment_stages(under)

    pt_under = @inferred lower(under, PhaseType)
    @test pt_under isa PhaseType{Vector{Float64}, Matrix{Float64}}
    @test pt_under.α ≈ PhaseType(lower(under)).α
    @test pt_under.S ≈ PhaseType(lower(under)).S

    pt_fixed = @inferred lower(under, PhaseType; phases = 5)
    @test length(pt_fixed.α) == 5
    @test -sum(transpose(pt_fixed.α) * inv(pt_fixed.S)) ≈ mean(under)

    # Over-dispersed (c² = 2 > 1): matches Gamma(0.5, 1.0).
    over = _DuckDelay(0.5, 0.5)
    ref_over = Gamma(0.5, 1.0)

    @test lower(over) isa PhaseType
    @test lower(over).α ≈ lower(ref_over).α
    @test lower(over).S ≈ lower(ref_over).S
    @test phase_type(over).α ≈ phase_type(ref_over).α
    @test phase_type(over).S ≈ phase_type(ref_over).S
    @test_throws ArgumentError compartment_stages(over; moment_match = true)

    pt_over = @inferred lower(over, PhaseType)
    @test pt_over.α ≈ lower(over).α
    @test pt_over.S ≈ lower(over).S

    pt_over_fixed = @inferred lower(over, PhaseType; phases = 4)
    @test length(pt_over_fixed.α) == 4

    # Element types and AD duals flow through duck-typed inputs.
    pt32 = @inferred lower(_DuckDelay(3.0f0, 3.0f0), PhaseType)
    @test pt32 isa PhaseType{Vector{Float32}, Matrix{Float32}}
    survival(pt, t) = sum(transpose(pt.α) * LoweredDistributions._matrix_exp(pt.S .* t))
    g_duck = ForwardDiff.derivative(
        θ -> survival(lower(_DuckDelay(3.0 * exp(θ), 3.0 * exp(2θ)), PhaseType), 5.0),
        0.2
    )
    g_ref = ForwardDiff.derivative(
        θ -> survival(lower(Gamma(3.0, exp(θ)), PhaseType), 5.0),
        0.2
    )
    @test g_duck ≈ g_ref rtol = 1.0e-10
end

@testitem "duck-typed wrappers reject scalars, arrays, lowerings, and invalid moments" begin
    using LoweredDistributions, Distributions, Statistics

    struct _DuckInvalid{M, V}
        m::M
        v::V
    end
    Statistics.mean(d::_DuckInvalid) = d.m
    Statistics.var(d::_DuckInvalid) = d.v

    for bad in (1, 2.5, [1.0, 2.0], [1.0 2.0; 3.0 4.0])
        @test_throws ArgumentError lower(bad)
        @test_throws ArgumentError lower(bad, PhaseType)
        @test_throws ArgumentError lower(bad, PhaseType; phases = 3)
        @test_throws ArgumentError phase_type(bad)
        @test_throws ArgumentError compartment_stages(bad)
        @test_throws ArgumentError compartment_stages(bad; moment_match = true)
        @test_throws ArgumentError ErlangChain(bad; moment_match = true)
    end

    for lowered in (
            lower(Exponential(2.0)), lower(Gamma(3.0, 1.5)),
            Coxian([1.0], [0.0]), lower(Gamma(0.5, 1.0)),
        )
        @test_throws ArgumentError lower(lowered)
        @test_throws ArgumentError lower(lowered, PhaseType)
        @test_throws ArgumentError phase_type(lowered)
        @test_throws ArgumentError compartment_stages(lowered)
    end

    # Existing ErlangChain(stages::AbstractVector{<:ChainStage}) constructor stays intact.
    stages = [ChainStage(:delay, 0.5, 3)]
    @test ErlangChain(stages).stages === stages

    for bad_moments in (
            _DuckInvalid(0.0, 1.0), _DuckInvalid(-1.0, 1.0),
            _DuckInvalid(1.0, 0.0), _DuckInvalid(Inf, 1.0), _DuckInvalid(1.0, NaN),
        )
        @test_throws ArgumentError lower(bad_moments)
        @test_throws ArgumentError lower(bad_moments, PhaseType)
    end
end

@testitem "backend extensions accept duck-typed delays through lower" begin
    using LoweredDistributions, Distributions, Catalyst, JumpProcesses, Statistics

    struct _DuckBackendDelay
        m::Float64
        v::Float64
    end
    Statistics.mean(d::_DuckBackendDelay) = d.m
    Statistics.var(d::_DuckBackendDelay) = d.v

    d = _DuckBackendDelay(4.5, 6.75)
    ref = Gamma(3.0, 1.5)

    # Catalyst
    t = Catalyst.default_t()
    @species From(t) To(t)
    built = linear_chain_reactions(d, From, To)
    built_ref = linear_chain_reactions(ref, From, To)
    @test length(built.reactions) == length(built_ref.reactions)
    @test built.reactions[1].rate ≈ built_ref.reactions[1].rate

    rs = reaction_system(d, From, To; name = :duck_chain)
    @test rs isa Catalyst.ReactionSystem
    @test length(Catalyst.reactions(rs)) == length(built_ref.reactions)

    # Non-chain AbstractLowering (e.g. CTMC) errors cleanly rather than recursing.
    m = lower(Exponential(2.0))
    @test_throws ArgumentError linear_chain_reactions(m, From, To)
    @test_throws ArgumentError reaction_system(m, From, To)
    @test_throws ArgumentError linear_chain_reactions(Exponential(2.0), From, To)

    # JumpProcesses
    jp = jump_problem(d, (0.0, 1.0))
    jp_ref = jump_problem(ref, (0.0, 1.0))
    @test jp.prob.u0 == jp_ref.prob.u0
    @test JumpProcesses.get_num_majumps(jp.massaction_jump) ==
        JumpProcesses.get_num_majumps(jp_ref.massaction_jump)
end
