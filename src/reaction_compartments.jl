# Catalyst reaction-network bridge (stubs; methods in the Catalyst weakdep
# extension, `ext/LoweredDistributionsCatalystExt.jl`). Turning an
# AbstractChainTrick's compartment structure into an actual ODE/CTMC model
# needs a reaction-network framework; Catalyst.jl is kept optional so the core
# stays Distributions-only. This is also the seam a later wave's
# MTK/OrdinaryDiffEq, AlgebraicPetri, or JumpProcesses backend extension can
# dispatch from, alongside or instead of Catalyst.

@doc raw"""
    linear_chain_reactions(chain::AbstractChainTrick, from, to; prefix = :stage)
    linear_chain_reactions(dist::Distribution, from, to; kwargs...)

Build the Catalyst reactions threading `from`, through one species per phase of
`chain` (or `lower(dist)`), to `to`.

Only defined when Catalyst.jl is loaded (`using Catalyst`); the methods live in
the `LoweredDistributionsCatalystExt` package extension.

The `Distribution` form needs `lower(dist) isa AbstractChainTrick`; a
distribution lowering to a bare [`CTMC`](@ref) (e.g. `lower(::Exponential)`,
the degenerate two-state form) is not a `from -> to` compartment pipe and is
out of scope for this bridge — pass `ErlangChain(dist)` explicitly, or lower it
via [`lower`](@ref) / [`compartment_stages`](@ref) directly, for the
Exponential/Erlang case.

# Arguments

  - `chain`: the [`AbstractChainTrick`](@ref) to build reactions for, or a
    `Distribution` that lowers to one.
  - `from`, `to`: the upstream and downstream Catalyst species.

# Keyword Arguments

  - `prefix`: a `Symbol` prefixing the generated sub-compartment species names
    (default `:stage`).

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: linear_chain_reactions

t = Catalyst.default_t()
@species From(t) To(t)
built = linear_chain_reactions(Gamma(3.0, 1.5), From, To; prefix = :I)
length(built.species)

# output

3
```

# See also

  - [`reaction_system`](@ref): wraps this into a full `ReactionSystem`.
  - [`lower`](@ref), [`AbstractChainTrick`](@ref): produce the `chain` this
    reads.
"""
function linear_chain_reactions end

function linear_chain_reactions(args...; kwargs...)
    throw(
        ArgumentError(
            "`linear_chain_reactions` needs Catalyst.jl; run " *
                "`using Catalyst` to load the reaction-network extension."
        )
    )
end

@doc raw"""
    reaction_system(chain::AbstractChainTrick, from, to; prefix = :stage, name = :lowered)
    reaction_system(dist::Distribution, from, to; kwargs...)

Build a Catalyst `ReactionSystem` for `chain` (or `lower(dist)`) between the
`from` and `to` species — [`linear_chain_reactions`](@ref) wrapped into a
complete model, ready for the Catalyst/ModelingToolkit ODE, SDE, or jump
conversion.

Only defined when Catalyst.jl is loaded (`using Catalyst`); the method lives in
the `LoweredDistributionsCatalystExt` package extension.

# Arguments

  - `chain`: the [`AbstractChainTrick`](@ref) to build the system for, or a
    `Distribution` that lowers to one (see [`linear_chain_reactions`](@ref) for
    the scope of that form).
  - `from`, `to`: the upstream and downstream Catalyst species.

# Keyword Arguments

  - `prefix`: a `Symbol` prefixing the generated sub-compartment species names
    (default `:stage`).
  - `name`: the `ReactionSystem`'s name (default `:lowered`).

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: reaction_system

t = Catalyst.default_t()
@species From(t) To(t)
rs = reaction_system(Gamma(3.0, 1.5), From, To; name = :chain)
length(Catalyst.reactions(rs))

# output

4
```

# See also

  - [`linear_chain_reactions`](@ref): the lower-level species/reaction builder
    this wraps.
"""
function reaction_system end

function reaction_system(args...; kwargs...)
    throw(
        ArgumentError(
            "`reaction_system` needs Catalyst.jl; run " *
                "`using Catalyst` to load the reaction-network extension."
        )
    )
end

@doc raw"""
    next_generation_matrices(rs, infected, values)

Split the reaction network `rs` into the new-infection matrix `F` and the transition matrix `V` of the infected species, at a disease-free state.

The infected species follow `dx/dt = (F - V) x` near that state.
`F` holds the rates at which new infections appear, and `V` is the transfer of infected individuals between the infected species and out of them.
The reproduction number is the spectral radius of `F V^-1`.
For a lowered delay with sub-generator `S`, `V` is `-transpose(S)`, so the same `V` also builds the [`MatrixExponential`](@ref) generation time of the model.

A reaction is a *new infection* when it consumes a species that is not infected and makes an infected species.
Its positive change to the infected species goes to `F`.
Every other flow, including the infected species a new-infection reaction consumes, goes to `V`.

Only defined when Catalyst.jl is loaded (`using Catalyst`); the method lives in the `LoweredDistributionsCatalystExt` package extension.

# Arguments

  - `rs`: a Catalyst `ReactionSystem`.
  - `infected`: a vector of the infected species, in the order of the rows and columns of `F` and `V`.
  - `values`: a `Dict` giving a number for every parameter and every species that is not infected, such as the disease-free population.
    The infected species are set to zero.

# Returns

A named tuple `(F, V)` of `Matrix{Float64}`.

# Examples

```jldoctest
using LoweredDistributions, Catalyst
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
(m.F, m.V)

# output

([0.0 0.5; 0.0 0.0], [0.2 0.0; -0.2 0.25])
```

# See also

  - [`MatrixExponential`](@ref): the generation-time law whose normaliser is the reproduction number.
  - [`reaction_system`](@ref): builds the reactions of a lowered delay.
"""
function next_generation_matrices end

function next_generation_matrices(args...; kwargs...)
    throw(
        ArgumentError(
            "`next_generation_matrices` needs Catalyst.jl; run " *
                "`using Catalyst` to load the reaction-network extension."
        )
    )
end
