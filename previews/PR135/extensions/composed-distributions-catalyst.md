# ComposedDistributions + Catalyst extension

`LoweredDistributionsComposedDistributionsCatalystExt` is loaded automatically when ComposedDistributions and Catalyst are available alongside LoweredDistributions.

## Scope

With it, [`lower`](/lib/public#LoweredDistributions.lower) writes one person's course, a tree of `sequential`, `resolve` and `compete` steps, as a Catalyst network with a delay on each reaction. Infection and other reactions can then be added, before the delays are turned into stages. [Catalyst: the reaction-network view](/tutorials/backend-catalyst#backend-catalyst) shows an outbreak built this way.

## Public API

The extension's docstrings render here.

LoweredDistributions.lower

```julia
lower(tree, ReactionSystem; start = :birth, name = :course)
```

Write one individual's course, a tree of ComposedDistributions, as a Catalyst network with a delay on each reaction.

Each event of the tree becomes a species, which holds the individuals between that event and the next. So `ill` in `sequential(:ill => a, :well => b)` is everyone who has become ill and is not yet well, as in `during(:ill)`.
- The steps of a `sequential` follow each other.

- The outcomes of a `compete` race, and the first to happen decides.

- The outcomes of a `resolve` each have a `share`, which is a parameter such as `ill_to_died_share`. The last share is what is left.

- An outcome that is itself a `sequential` carries on with its steps.

The result has the delays as labels, and is not complete. Add other reactions, such as infection, with Catalyst's `extend` and `complete`, and then call [`lower`](/lib/public#LoweredDistributions.lower) on the network to turn the delays into stages.

**Arguments**
- `tree`: a tree of `sequential`, `resolve` and `compete`. Individuals in a `parallel` or `choose` tree are not in one place at a time, which is an error.

**Keyword Arguments**
- `start`: the species of those whose course has just started.

- `name`: the name of the network.

**Examples**

```julia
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

**See also**
- [`lower`](/lib/public#LoweredDistributions.lower) for a network, and the labels it reads.
