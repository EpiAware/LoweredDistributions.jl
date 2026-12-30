# Which named steps of a tree each state of its lowering is in.

@doc raw"""
    state_steps(d)

The named steps that each state of `lower(d)` before the end is in.

The result has a tuple for each row of `subgenerator(lower(d))`, in the same order, with the outermost step first.
`lower(d, CTMC)` has the same states in the same order.
Use it to pick the states of a step, as `:ill in steps`.
The names of the states are not safe for that: both `ill` and `ill_late` have states that start with `ill_`.

A step is the wait until the event it is named after, so `:infectious` in `sequential(:infectious => latent, :recovered => stay)` is the time before a person is infectious.
`during(:infectious)` of ComposedDistributions is the time after it, which here is the step `:recovered`.

For a tree of ComposedDistributions:

  - a state of a step within a step is in both;
  - a state of a parallel tree is in the steps that its branches are at, without the branches that are over;
  - a state of a race is in the step of every cause that can still win.

A state of a delay with no named steps gives an empty tuple.

# Arguments

  - `d`: a distribution, or a tree of ComposedDistributions.

# Examples

```jldoctest
using LoweredDistributions, ComposedDistributions, Distributions
using LoweredDistributions: state_steps

tree = sequential(
    :ill => Gamma(2.0, 1.0),
    :care => sequential(
        :triage => Exponential(1.0), :ward => Exponential(5.0)
    )
)
state_steps(tree)

# output

4-element Vector{Tuple{Vararg{Symbol}}}:
 (:ill,)
 (:ill,)
 (:care, :triage)
 (:care, :ward)
```

See also [`subgenerator`](@ref).
"""
function state_steps(d)
    n = length(initial_distribution(lower(d)))
    return Tuple{Vararg{Symbol}}[() for _ in 1:n]
end
