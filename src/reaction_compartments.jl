# Reactions from a lowered delay. The Catalyst extension builds them, in
# `ext/LoweredDistributionsCatalystExt.jl`.

const _Stages = Union{AbstractChainTrick, CTMC}

@doc raw"""
    linear_chain_reactions(delay, from, to; prefix = nothing)
    linear_chain_reactions(delay, to; prefix = nothing)

Build the Catalyst species and reactions that move individuals from `from` to
`to` after a time that follows `delay`.

Each reaction's rate is a parameter of the network, with the delay's rate as its default.
A model can then be fitted without building the network again: [`linear_chain_rates`](@ref) gives the values for another delay with the same stages.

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

  - `prefix`: a `Symbol` that starts the names of the new species and rates, which are then numbered (default `nothing`).
    With `nothing` the names hold the species that the delay joins, such as `I_to_R_stage2` and `I_to_R_rate1`.
    The stages of a [`CTMC`](@ref) then keep the names of its states, and `lower(tree, CTMC)` names each after its step.
    Two delays between the same two species, or two copies of a `CTMC`, each need their own prefix.
    Catalyst joins two species or two parameters of the same name with no error.

# Returns

A named tuple of `species`, the stages with `from` first, `reactions`, and `rates`, the parameters.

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
  - [`linear_chain_rates`](@ref): the values of `rates` for another delay.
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
    linear_chain_rates(delay, from, to)
    linear_chain_rates(delay, to)

The values that `delay` gives to the `rates` of [`linear_chain_reactions`](@ref), in the same order.

Use it to fit a delay inside a larger model.
Build the network once, then set its rates from each new delay.
The new delay must have the same stages as the one the network was built from.

It does not need Catalyst.jl.

# Arguments

  - `delay`: a distribution, or its lowering from [`lower`](@ref).
  - `from`, `to`: as given to `linear_chain_reactions`.
    Only whether `from` is given matters here.

# Examples

```jldoctest
using LoweredDistributions, Distributions, Catalyst
using LoweredDistributions: linear_chain_rates, linear_chain_reactions

t = Catalyst.default_t()
@species I(t) R(t)
built = linear_chain_reactions(Gamma(3.0, 1.0), I, R)
string.(built.rates) .=> linear_chain_rates(Gamma(3.0, 2.0), I, R)

# output

3-element Vector{Pair{String, Float64}}:
 "I_to_R_rate1" => 0.5
 "I_to_R_rate2" => 0.5
 "I_to_R_rate3" => 0.5
```

# See also

  - [`with_parameters`](@ref): new rates for the lowered delay itself.
"""
function linear_chain_rates(delay, species...)
    return linear_chain_rates(lower(delay), species...)
end
linear_chain_rates(chain::_Stages, to) = map(last, _moves(PhaseType(chain)))
function linear_chain_rates(chain::_Stages, from, to)
    return map(last, _moves(_single_start(PhaseType(chain))))
end
function linear_chain_rates(m::PiecewiseCTMC, from, to)
    length(m.chain.states) == 2 || throw(
        ArgumentError(
            "only a piecewise hazard on one exponential stage has reactions; " *
                "this one has $(length(m.chain.states)) states"
        )
    )
    return [m.chain.Q[1, 2]; m.multipliers]
end

# The moves of a delay as `(i, j, rate)`, row by row, where `j` is one more than
# the number of stages for the move out of the delay. The exit rate of a stage
# with no way out can be rounding error, which is not a move.
function _moves(pt::PhaseType)
    S = pt.S
    k = size(S, 1)
    rate(i, j) = j > k ? -sum(S[i, :]) : S[i, j]
    return [
        (i, j, rate(i, j)) for i in 1:k for j in 1:(k + 1)
            if i != j && rate(i, j) > -8 * eps() * S[i, i]
    ]
end

# The same law with every individual starting in one stage, so that stage can be
# the `from` species. A mixture of two exponentials becomes the faster stage,
# then the slower one with some probability.
function _single_start(pt::PhaseType)
    α, S = pt.α, pt.S
    count(>(0), α) == 1 && return pt
    if length(α) == 2 && iszero(S[1, 2]) && iszero(S[2, 1])
        fast, slow = S[1, 1] <= S[2, 2] ? (1, 2) : (2, 1)
        λ, μ = -S[fast, fast], -S[slow, slow]
        onward = α[slow] * (λ - μ)
        return PhaseType([one(λ), zero(λ)], [-λ onward; zero(λ) -μ])
    end
    throw(
        ArgumentError(
            "this delay starts in $(count(>(0), α)) of its stages, so `from` " *
                "cannot be the first one. Use " *
                "`linear_chain_reactions(delay, to)` for the stages alone, " *
                "and split arrivals between them with " *
                "`initial_distribution(delay)`"
        )
    )
end

@doc raw"""
    reaction_system(delay, from, to; prefix = nothing, name = :lowered)

Build a Catalyst `ReactionSystem` that moves individuals from `from` to `to`
after a time that follows `delay`.

It holds the reactions of [`linear_chain_reactions`](@ref), which describes how `from` and the rates are used.

Only defined when Catalyst.jl is loaded (`using Catalyst`).

# Arguments

  - `delay`: a distribution, or its lowering from [`lower`](@ref).
  - `from`, `to`: the Catalyst species before and after the delay.

# Keyword Arguments

  - `prefix`: a `Symbol` that starts the names of the new species and rates, as for `linear_chain_reactions` (default `nothing`).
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
  - `values`: a `Dict` giving a number for every parameter with no default and every species that is not infected, such as the disease-free population.
    The infected species are set to zero.
    A parameter with a default, such as the rate of a lowered delay, can be left out.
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

# What the labels of a reaction with a delay say, and whether they make sense.
# The Catalyst extension adds the methods, and those that also need another
# package call them.
function _label end
function _check_only_reactions end
function _check_delayed end
function _check_shares end

# The expected counts of a network, which an extension adds a method to.
function _network_counts(network; kwargs...)
    throw(
        ArgumentError(
            "the expected counts of a network need `using " *
                "CensoredDistributions, ComposableRecurrences, " *
                "ComposedDistributions`"
        )
    )
end
