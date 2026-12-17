@testitem "linear_chain_reactions needs Catalyst" begin
    using LoweredDistributions
    using LoweredDistributions: linear_chain_reactions, reaction_system

    @test_throws ArgumentError linear_chain_reactions(1, 2, 3)
    @test_throws ArgumentError reaction_system(1, 2, 3)
    @test_throws ArgumentError LoweredDistributions.next_generation_matrices(
        1, 2, 3
    )
end

@testitem "linear_chain_reactions builds an Erlang chain of reactions" begin
    using LoweredDistributions, Distributions, Catalyst
    using LoweredDistributions: compartment_stages, linear_chain_reactions

    t = Catalyst.default_t()
    @species From(t) To(t)
    chain = lower(Gamma(3.0, 1.5))         # ErlangChain, 3 compartments
    built = linear_chain_reactions(chain, From, To; prefix = :I)
    @test length(built.species) == 3
    @test length(built.entry) == 1
    @test length(built.internal) == 3      # 2 interior hops + 1 exit
    @test length(built.reactions) == 4

    # The per-stage rate matches the compartment_stages rate throughout.
    rate = compartment_stages(Gamma(3.0, 1.5))[1].rate
    for rx in built.reactions
        @test rx.rate ≈ rate
    end
end

@testitem "linear_chain_reactions dispatches a Distribution through lower" begin
    using LoweredDistributions, Distributions, Catalyst
    using LoweredDistributions: linear_chain_reactions

    t = Catalyst.default_t()
    @species From(t) To(t)
    # Gamma lowers to an ErlangChain (an AbstractChainTrick); a bare
    # Exponential lowers to a degenerate CTMC instead (see lower(::Exponential))
    # and is out of scope for this reaction-network bridge in wave 1.
    d = Gamma(3.0, 1.5)
    a = linear_chain_reactions(d, From, To)
    b = linear_chain_reactions(lower(d), From, To)
    @test length(a.reactions) == length(b.reactions)
    @test a.reactions[1].rate ≈ b.reactions[1].rate
end

@testitem "linear_chain_reactions handles a branching PhaseType" begin
    using LoweredDistributions, Distributions, Catalyst
    using LoweredDistributions: linear_chain_reactions

    t = Catalyst.default_t()
    @species From(t) To(t)
    d = Gamma(0.5, 1.0)                    # over-dispersed -> PhaseType
    chain = lower(d)
    @test chain isa PhaseType
    built = linear_chain_reactions(chain, From, To)
    @test length(built.species) == 2
    @test length(built.entry) == 2         # both phases have α_j > 0
    @test length(built.internal) == 2      # no off-diagonal hops, 2 exits

    # The entry reactions race for `from`; an individual is routed to phase j
    # with probability rate_j / sum(rate) under Catalyst's mass-action
    # semantics. That must reproduce α exactly — NOT be skewed by each
    # phase's own (different) exit rate, since the two phases here have
    # different rates by construction (a hyperexponential fit).
    entry_rates = [rx.rate for rx in built.entry]
    @test chain.S[1, 1] != chain.S[2, 2]   # phases genuinely differ in rate
    @test entry_rates ./ sum(entry_rates) ≈ chain.α
end

@testitem "linear_chain_reactions entry race is correct when phase 1 has α = 0" begin
    using LoweredDistributions, Distributions, Catalyst
    using LoweredDistributions: linear_chain_reactions

    t = Catalyst.default_t()
    @species From(t) To(t)
    # A hand-built PhaseType where phase 1 is never entered (α[1] = 0) and
    # phase 1's own rate differs from phase 2's — the entry-rate race must
    # still reproduce α exactly, using μ = -S[1, 1] purely as an arbitrary
    # shared positive scale (see the note in the Catalyst ext), not because
    # phase 1 is itself entered.
    α = [0.0, 1.0]
    S = [-5.0 0.0; 0.0 -0.3]
    chain = PhaseType(α, S)
    built = linear_chain_reactions(chain, From, To)
    @test length(built.entry) == 1           # only phase 2 has α_j > 0
    @test built.entry[1].rate ≈ α[2] * (-S[1, 1])
    # Phase 2 alone races (trivially wins with probability 1); the interesting
    # check is that build succeeds and uses the α[1] = 0 case without error.
end

@testitem "reaction_system wraps linear_chain_reactions into a ReactionSystem" begin
    using LoweredDistributions, Distributions, Catalyst
    using LoweredDistributions: reaction_system

    t = Catalyst.default_t()
    @species From(t) To(t)
    rs = reaction_system(Gamma(3.0, 1.5), From, To; name = :test_chain)
    @test rs isa Catalyst.ReactionSystem
    @test length(Catalyst.reactions(rs)) == 4
end

@testitem "next_generation_matrices splits an SEIR network into F and V" begin
    using LoweredDistributions, Catalyst, LinearAlgebra
    using LoweredDistributions: next_generation_matrices

    rs = @reaction_network begin
        beta, S + I --> E + I
        sigma, E --> I
        gamma, I --> R
    end
    S, I, E, R = Catalyst.species(rs)
    beta, sigma, gamma = Catalyst.parameters(rs)
    values = Dict(S => 1.0, R => 0.0, beta => 0.5, sigma => 0.2, gamma => 0.25)
    m = next_generation_matrices(rs, [E, I], values)
    @test m.F == [0.0 0.5; 0.0 0.0]
    @test m.V == [0.2 0.0; -0.2 0.25]
    # R0 = beta S / gamma, the spectral radius of F V^-1.
    @test maximum(abs, eigvals(m.F * inv(m.V))) ≈ 0.5 / 0.25
    # The order of `infected` is the order of the rows and columns.
    swapped = next_generation_matrices(rs, [I, E], values)
    @test swapped.F == [0.0 0.0; 0.5 0.0]
    @test swapped.V == [0.25 -0.2; 0.0 0.2]
end

@testitem "next_generation_matrices V is the negated transpose of the sub-generator" begin
    using LoweredDistributions, Catalyst, Distributions, LinearAlgebra
    using LoweredDistributions: next_generation_matrices, MatrixExponential
    using LoweredDistributions: initial_distribution, subgenerator

    rs = @reaction_network begin
        beta, S + I --> E + I
        sigma, E --> I
        gamma, I --> R
    end
    S, I, E, R = Catalyst.species(rs)
    beta, sigma, gamma = Catalyst.parameters(rs)
    values = Dict(S => 1.0, R => 0.0, beta => 0.5, sigma => 0.2, gamma => 0.25)
    m = next_generation_matrices(rs, [E, I], values)
    # The latent stage then the infectious stage, as a phase-type chain.
    S_chain = [-0.2 0.2; 0.0 -0.25]
    @test m.V == -transpose(S_chain)
    # New infections enter the first stage and the infectiousness is the column
    # sum of F, so the normaliser of the generation time is R0.
    v = vec(sum(m.F; dims = 1))
    d = MatrixExponential([1.0, 0.0], -transpose(m.V), v)
    @test d.norm ≈ maximum(abs, eigvals(m.F * inv(m.V)))
end

@testitem "next_generation_matrices counts an infector consumed by infection" begin
    using LoweredDistributions, Catalyst
    using LoweredDistributions: next_generation_matrices

    rs = @reaction_network begin
        beta, S + I --> 2I
        gamma, I --> R
        mu, I --> 0
    end
    S, I, R = Catalyst.species(rs)
    beta, gamma, mu = Catalyst.parameters(rs)
    values = Dict(S => 100.0, R => 0.0, beta => 0.01, gamma => 0.2, mu => 0.05)
    m = next_generation_matrices(rs, [I], values)
    @test m.F == fill(1.0, 1, 1)
    @test m.V == fill(0.25, 1, 1)
end

@testitem "next_generation_matrices rejects bad input" begin
    using LoweredDistributions, Catalyst
    using LoweredDistributions: next_generation_matrices

    rs = @reaction_network begin
        beta, S + I --> E + I
        sigma, E --> I
        gamma, I --> R
    end
    S, I, E, R = Catalyst.species(rs)
    beta, sigma, gamma = Catalyst.parameters(rs)
    partial = Dict(S => 1.0)
    @test_throws ArgumentError next_generation_matrices(rs, [E, I], partial)
    other = @reaction_network begin
        k, A --> B
    end
    A = first(Catalyst.species(other))
    full = Dict(S => 1.0, R => 0.0, beta => 0.5, sigma => 0.2, gamma => 0.25)
    @test_throws ArgumentError next_generation_matrices(rs, [A], full)
end
