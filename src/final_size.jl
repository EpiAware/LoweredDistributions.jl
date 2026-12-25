# The final size of an outbreak in a small closed population.

@doc raw"""
    final_size(n, β, infectious_period::Exponential)

The distribution of the total number infected in a household of `n` people that starts with one infectious case.

The within-household epidemic is a Markov chain on `(susceptible, infectious)` counts.
Each susceptible is infected by each infectious person at rate `β`, and each infectious person recovers at rate `1 / mean(infectious_period)`.
The probability of each final size is summed over the order of infections and recoveries.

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

  - [`ctmc`](@ref) and [`absorption_probability`](@ref): the same epidemic as a chain, for a question this does not answer.
"""
function final_size(n::Integer, β::Real, infectious_period::Exponential)
    n >= 1 ||
        throw(ArgumentError("the household size must be at least one; got $n"))
    β >= 0 || throw(
        ArgumentError("the infection rate must be non-negative; got $β")
    )
    probs = _size_probabilities(Int(n), β, inv(mean(infectious_period)))
    return Distributions.DiscreteNonParametric(collect(1:n), probs)
end

# With `s` susceptible and `i` infectious, the next event is an infection with
# probability `βs / (βs + γ)`, whatever `i` is, and a recovery otherwise.
# `visit[i]` is the probability of ever being at `(s, i)`, for one `s` at a
# time from `n - 1` down. The outbreak ends with `s` left when the last
# infectious person recovers.
function _size_probabilities(n::Int, β::Real, γ::Real)
    T = typeof(float(β * γ))
    probs = Vector{T}(undef, n)
    visit = zeros(T, n + 1)
    visit[1] = one(T)
    for s in (n - 1):-1:0
        infect = β * s / (β * s + γ)
        recover = γ / (β * s + γ)
        for i in (n - s - 1):-1:1
            visit[i] += visit[i + 1] * recover
        end
        probs[n - s] = visit[1] * recover
        for i in (n - s + 1):-1:2
            visit[i] = visit[i - 1] * infect
        end
        visit[1] = zero(T)
    end
    return probs
end
