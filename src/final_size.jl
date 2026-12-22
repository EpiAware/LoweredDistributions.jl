# The final size of an outbreak in a small closed population.

@doc raw"""
    final_size(n, β, infectious_period::Exponential)

The distribution of the total number infected in a household of `n` people that starts with one infectious case.

The within-household epidemic is a Markov chain on `(susceptible, infectious)` counts.
Each susceptible is infected by each infectious person at rate `β`, and each infectious person recovers at rate `1 / mean(infectious_period)`.
The chain is built with [`ctmc`](@ref) and the probability of each final size is read off the absorbing states with [`absorption_probability`](@ref).

Returns a `DiscreteNonParametric` on `1:n`: the index case counts, so the support starts at one.

# Arguments

  - `n`: the household size, a positive integer.
  - `β`: the per-pair infection rate, non-negative.
  - `infectious_period`: an `Exponential`; a general period needs extra stages and is not supported.

# Examples

```jldoctest
julia> using LoweredDistributions, Distributions

julia> using LoweredDistributions: final_size

julia> fs = final_size(3, 0.0, Exponential(2.0));

julia> pdf(fs, 1)
1.0
```

# See also

  - [`ctmc`](@ref) and [`absorption_probability`](@ref): the chain and the read-out this is built from.
"""
function final_size(n::Integer, β::Real, infectious_period::Exponential)
    n >= 1 ||
        throw(ArgumentError("the household size must be at least one; got $n"))
    β >= 0 || throw(
        ArgumentError("the infection rate must be non-negative; got $β")
    )
    γ = inv(mean(infectious_period))
    m = _household_chain(n, β, γ)
    # The number of states is only known at run time, so the type is given.
    T = typeof(float(β * γ))
    probs = T[absorption_probability(m, _size_state(k)) for k in 1:n]
    return Distributions.DiscreteNonParametric(
        collect(1:n), probs ./ sum(probs)
    )
end

_size_state(k::Integer) = Symbol("size_", k)
_household_state(s::Integer, i::Integer) = Symbol("s", s, "i", i)

# Transient states are `(s, i)` with at least one infectious; the absorbing
# state for `k` ever infected is `size_k`, reached when the last infectious
# recovers with `n - k` susceptibles left.
function _household_chain(n::Integer, β::Real, γ::Real)
    T = typeof(float(β * γ))
    specs = Pair{Symbol, Tuple{Vararg{Pair{Symbol, T}}}}[]
    for s in (n - 1):-1:0, i in 1:(n - s)
        recover = i == 1 ? _size_state(n - s) : _household_state(s, i - 1)
        edges = Pair{Symbol, T}[recover => i * γ]
        s > 0 && β > 0 &&
            push!(edges, _household_state(s - 1, i + 1) => β * s * i)
        push!(specs, _household_state(s, i) => Tuple(edges))
    end
    return ctmc(specs...)
end
