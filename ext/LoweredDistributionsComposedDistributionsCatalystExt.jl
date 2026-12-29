module LoweredDistributionsComposedDistributionsCatalystExt

# The course of one individual, written as a tree, as a Catalyst network.

import LoweredDistributions: lower
using Catalyst: Catalyst, Reaction, ReactionSystem, @parameters, @species,
    default_t
using ComposedDistributions: ComposedDistributions, AbstractOneOf, Choose,
    Compete, NoEvent, Parallel, Resolve, Sequential, component_names

const _Course = Union{Sequential, Resolve, Compete}

@doc raw"""
    lower(tree, ReactionSystem; start = :birth, name = :course)

Write one individual's course, a tree of ComposedDistributions, as a Catalyst
network with a delay on each reaction.

Each event of the tree becomes a species, which holds the individuals between
that event and the next.
So `ill` in `sequential(:ill => a, :well => b)` is everyone who has become ill
and is not yet well, as in `during(:ill)`.

  - The steps of a `sequential` follow each other.
  - The outcomes of a `compete` race, and the first to happen decides.
  - The outcomes of a `resolve` each have a `share`, which is a parameter such
    as `ill_to_died_share`.
    The last share is what is left.
  - An outcome that is itself a `sequential` carries on with its steps.

The result has the delays as labels, and is not complete.
Add other reactions, such as infection, with Catalyst's `extend` and
`complete`, and then call [`lower`](@ref) on the network to turn the delays
into stages.

# Arguments

  - `tree`: a tree of `sequential`, `resolve` and `compete`.
    Individuals in a `parallel` or `choose` tree are not in one place at a
    time, which is an error.

# Keyword Arguments

  - `start`: the species of those whose course has just started.
  - `name`: the name of the network.

# Examples

```jldoctest
using LoweredDistributions, ComposedDistributions, Distributions, Catalyst

course = sequential(
    :ill => Gamma(2.0, 1.5),
    :over => compete(:died => Exponential(20.0), :recovered => Exponential(5.0))
)
person = lower(course, ReactionSystem; start = :latent)
infection = @network_component begin
    b, S + ill --> latent + ill
end
outbreak = complete(extend(infection, person; name = :outbreak))
reactions(lower(outbreak))

# output

5-element Vector{Reaction}:
 b, S + ill_1 --> latent_1 + ill_1
 latent_to_ill_rate1, latent_1 --> latent_2
 latent_to_ill_rate2, latent_2 --> ill_1
 ill_to_died_rate1, ill_1 --> died
 ill_to_recovered_rate1, ill_1 --> recovered
```

# See also

  - [`lower`](@ref) for a network, and the labels it reads.
"""
function lower(
        tree::_Course, ::Type{ReactionSystem}; start::Symbol = :birth,
        name::Symbol = :course
    )
    out, shares = Reaction[], Any[]
    _steps!((; out, shares), tree, start)
    events = [start; map(r -> Catalyst.getname(only(r.products)), out)]
    allunique(events) || throw(
        ArgumentError(
            "each event of the course becomes a species, so each needs its " *
                "own name; got " * join(events, ", ")
        )
    )
    return ReactionSystem(
        out, default_t(), map(_species, events), [_waits(); shares]; name
    )
end
function lower(tree::Union{Parallel, Choose}, ::Type{ReactionSystem}; kwargs...)
    return _throw_not_one_species(tree)
end

# A species is named after the event that starts it. `state_steps` is not used,
# as it names a state after the event that the state waits for.

# Add the steps of `node`, for someone in the species `here`, and return the
# species that they end in, or `nothing` when that is one of several. `share`
# is the chance of the way that the steps are on, which goes on the first.
function _steps!(net, node::Sequential, here, _ = nothing, share = nothing)
    for (name, step) in zip(component_names(node), node.components)
        here === nothing && throw(
            ArgumentError(
                "the step `$name` comes after a step with several outcomes, " *
                    "and a species says only which one happened; put `$name` " *
                    "inside each outcome that it follows"
            )
        )
        here = _steps!(net, step, here, name, share)
        share = nothing
    end
    return here
end
function _steps!(net, node::AbstractOneOf, here, _ = nothing, share = nothing)
    share === nothing || throw(
        ArgumentError(
            "an outcome of `resolve` starts with a step that has several " *
                "outcomes of its own; give it a step before them, or write " *
                "the outcomes as one `resolve`"
        )
    )
    names = component_names(node)
    shares = _shares!(net, node, here)
    for (delay, name, chance) in zip(node.delays, names, shares)
        _steps!(net, delay, here, name, chance)
    end
    return nothing
end
function _steps!(net, delay, here, name, share = nothing)
    label = share === nothing ? () : (:share => share,)
    push!(
        net.out, Reaction(
            _waits(), [_species(here)], [_species(name)];
            metadata = Pair{Symbol, Any}[:delay => delay, label...]
        )
    )
    return name
end
_steps!(net, tree::Union{Parallel, Choose}, args...) =
    _throw_not_one_species(tree)
_steps!(net, ::NoEvent, here, name, share = nothing) = throw(
    ArgumentError(
        "the outcome `$name` never happens, so there is no end to its stay " *
            "in `$here`; give it a delay, such as the time to recovery"
    )
)

# The shares of a split are parameters, but for the last, which is the rest.
_shares!(net, node::Compete, here) = map(_ -> nothing, node.delays)
function _shares!(net, node::Resolve, here)
    names, chances = component_names(node), node.branch_probs
    first_ones = map(names[1:(end - 1)], chances[1:(end - 1)]) do name, chance
        share = Symbol(here, :_to_, name, :_share)
        return only(@parameters $share = chance)
    end
    append!(net.shares, first_ones)
    return [first_ones...; 1 - sum(first_ones; init = 0)]
end

_waits() = only(@parameters waits)
function _species(name)
    t = default_t()
    return only(@species $name(t))
end

@noinline function _throw_not_one_species(tree)
    throw(
        ArgumentError(
            "a `$(nameof(typeof(tree)))` is not one path, so an individual " *
                "in it is not in one species at a time; use a tree of " *
                "`sequential`, `resolve` and `compete`"
        )
    )
end

end
