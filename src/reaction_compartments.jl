# Stubs for the Catalyst extension, `ext/LoweredDistributionsCatalystExt.jl`.

@doc raw"""
    linear_chain_reactions(delay, from, to; prefix = nothing)
    linear_chain_reactions(delay, to; prefix = nothing)

Build the Catalyst species and reactions that move individuals from `from` to
`to` after a time that follows `delay`.

`from` is the first stage of the delay.
An individual that enters `from` reaches `to` after a time drawn from the
lowered delay, with one new species for each further stage.

A delay more variable than an exponential starts in either of two stages.
It is rebuilt as an equivalent chain that starts in one.
Any other delay that starts in several stages throws an `ArgumentError`; use the
form without `from`, which returns every stage as a new species, and split
arrivals between them with [`initial_distribution`](@ref).

Only defined when Catalyst.jl is loaded (`using Catalyst`).

# Arguments

  - `delay`: a distribution, or its lowering from [`lower`](@ref).
  - `from`, `to`: the Catalyst species before and after the delay.

# Keyword Arguments

  - `prefix`: a `Symbol` that starts the names of the new species, which are
    then numbered (default `nothing`).
    With `nothing`, the stages of a [`CTMC`](@ref) keep the names of its states,
    and those of any other delay are `stage2`, `stage3` and so on.
    `lower(tree, CTMC)` names each stage after its step.

# Returns

A named tuple of `species`, the stages with `from` first, and `reactions`.

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: linear_chain_reactions

t = Catalyst.default_t()
@species I(t) R(t)
built = linear_chain_reactions(Gamma(3.0, 1.5), I, R; prefix = :I)
string.(built.species)

# output

3-element Vector{String}:
 "I(t)"
 "I2(t)"
 "I3(t)"
```

# See also

  - [`reaction_system`](@ref): the same reactions as a `ReactionSystem`.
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
    reaction_system(delay, from, to; prefix = nothing, name = :lowered)

Build a Catalyst `ReactionSystem` that moves individuals from `from` to `to`
after a time that follows `delay`.

It holds the reactions of [`linear_chain_reactions`](@ref), which describes how
`from` is used.

Only defined when Catalyst.jl is loaded (`using Catalyst`).

# Arguments

  - `delay`: a distribution, or its lowering from [`lower`](@ref).
  - `from`, `to`: the Catalyst species before and after the delay.

# Keyword Arguments

  - `prefix`: a `Symbol` that starts the names of the new species, which are
    then numbered (default `nothing`).
    With `nothing`, the stages of a [`CTMC`](@ref) keep the names of its states,
    and those of any other delay are `stage2`, `stage3` and so on.
    `lower(tree, CTMC)` names each stage after its step.
  - `name`: the `ReactionSystem`'s name (default `:lowered`).

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: reaction_system

t = Catalyst.default_t()
@species I(t) R(t)
rs = reaction_system(Gamma(3.0, 1.5), I, R; name = :chain)
length(Catalyst.reactions(rs))

# output

3
```

# See also

  - [`linear_chain_reactions`](@ref): the species and reactions on their own, to
    add to a larger model.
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
    When a rate changes over time, it also gives the time, as `t => 2.0`, and the matrices are those of the rates at that time.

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
