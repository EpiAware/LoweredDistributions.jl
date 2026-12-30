# Catalyst extension

`LoweredDistributionsCatalystExt` is loaded automatically when Catalyst is available alongside LoweredDistributions.

## Scope

With it, [`lower`](/lib/public#LoweredDistributions.lower) takes a Catalyst network whose reactions have delays, and turns each delay into stages. [Catalyst: the reaction-network view](/tutorials/backend-catalyst#backend-catalyst) shows a model with some.

With ComposedDistributions loaded as well, [another extension](/extensions/composed-distributions-catalyst#extension-composed-distributions-catalyst) writes one person's course as such a network.

The extension adds the Catalyst methods of `reaction_system`, `linear_chain_reactions` and `next_generation_matrices`. They turn a lowering into a reaction network, or into a chain of reactions between two species. `next_generation_matrices` returns the new-infection and transition matrices of a reaction system for a set of infected species.

See [`reaction_system`](/lib/public#LoweredDistributions.reaction_system), [`linear_chain_reactions`](/lib/public#LoweredDistributions.linear_chain_reactions) and [`next_generation_matrices`](/lib/public#LoweredDistributions.next_generation_matrices).

## Public API

The extension's docstrings render here.

LoweredDistributions.lower

```julia
lower(network::ReactionSystem, Expectation; values, max_delay,
    cutoff = 1e-3, width = 1)
```

Give the expected number of people who enter each species of a Catalyst network on each day, as one operator for each species.

`daily.E`, for the species people enter when infected, takes contact on each day relative to usual and gives new infections. Every other operator, such as `daily.H`, takes the counts of new infections and gives the counts of those who enter its species.

The delays are used as they are, with no stages. The network is an ODE in all but the steps: the counts are an approximation in which people are spread evenly over each step, and it closes in on the ODE as `width` gets smaller.

**Arguments**
- `network`: a `ReactionSystem` with delays as [`lower`](/lib/public#LoweredDistributions.lower) reads them, and infection written as `S + I --> E + I` or `S + I --> 2I`. Several species can infect, and there can be several groups, each with susceptible people of its own. The species of the groups start their names the same, as `E_child` and `E_adult` do, and share one operator, `daily.E`, whose counts have a row for each group in the order of the reactions of infection. A reaction with a plain rate is an exponential delay. Nobody can come back to a species, and only infection takes from the susceptible people.

**Keyword Arguments**
- `values`: a number for each parameter and for the susceptible people at the start, as pairs or a named tuple. Without it the result is a function of the values, which reads the network once and is the one to use in a fit.

- `max_delay`: the longest time from infection that is followed, in the unit of the delays. Without it, the time that leaves out a share `cutoff` of each delay.

- `cutoff`: the share of people who can still be on their way after `max_delay` before it is an error, or `nothing` to allow any.

- `width`: the length of a step, in the unit of the delays.

**Returns**

A named tuple. The first operator is a `Recurrence`, called as `daily.E(contact; history = first_cases)`. `contact` has a number for each day after the first cases, or is one number for them all with `stop` as how many. The people in `history` are on top of the susceptible ones. The others are `Convolution`s, and want the first cases too, as in `daily.H([first_cases; infected])`.

**Examples**

```julia
using LoweredDistributions, Distributions, Catalyst
using CensoredDistributions, ComposableRecurrences, ComposedDistributions
using LoweredDistributions: Expectation

seihr = @reaction_network begin
    b, S + I --> E + I
    waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
    waits, I --> H, [delay = $(Gamma(2.0, 3.0)), share = 0.1]
    waits, I --> R, [delay = $(Gamma(3.0, 1.6)), share = 0.9]
end
daily = lower(
    seihr, Expectation; values = [:S => 4990, :b => 9.5e-5], max_delay = 60
)
# 0.6 is a day with 40% less contact than usual.
contact = [30 <= day < 60 ? 0.6 : 1.0 for day in 2:80]
infected = daily.E(contact; history = [10.0])
admitted = daily.H([10.0; infected])
round.(Int, (sum(infected), sum(admitted)))

# output

(3342, 309)
```

LoweredDistributions.lower

```julia
lower(network::ReactionSystem; name = nameof(network))
```

Turn the delays written on the reactions of a Catalyst network into stages.

A delay is a label on a reaction whose rate is `waits`:

```julia
waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
```

The result is an ordinary network, which Catalyst solves as an ODE, an SDE or random jumps. `waits` has no value, so a network that has not been lowered can't be solved.

A species that a delay leaves becomes one species for each stage, `E_1`, `E_2` and so on, and `E` is their sum, as in `solution[network.E]`. Whoever enters starts in the first stage, so starting numbers go on `E_1`. With different delays for each `share`, the stages of the first reaction come first, then those of the next, and each has a first stage of its own. Stages stand for time spent in a state, so the network is one of a population.

**Labels**
- `delay`: the time from entering the species on the left to the reaction, as a distribution or its lowering. Several delays out of one species race, and the first to end decides. Its rates are parameters such as `E_to_I_rate1`, with the values that [`linear_chain_rates`](/lib/public#LoweredDistributions.linear_chain_rates) gives. The scale can be a parameter of the network, as in `Erlang(2, θ)`, and is then the parameter in place of the rates. `Gamma` and `Exponential` take one with `check_args = false`.

- `share`: the share of people who take this reaction. The shares out of one species add up to 1. With the same delay on each reaction, people are split when it ends. With different delays they are split on the way in, and each waits for the delay of their own way out. A share can be a parameter, as in `p` and `1 - p`, and `p` must then be between 0 and 1, which is not checked.

- `delay_name`: what the names of the rates start with, such as `"latent"`. The same delay can have one name in several places, such as in every age group, and then has one set of rates.

- `keep_stage`: for a reaction without a delay between two species with the same delay. With `true` people carry on where they were, as when they move to another place, and with `false` they start again.

**Arguments**
- `network`: a `ReactionSystem` that holds reactions only.

**Keyword Arguments**
- `name`: the name of the new network.

**Examples**

```julia
using LoweredDistributions, Distributions, Catalyst

seir = @reaction_network begin
    b / N, S + I --> E + I
    waits, E --> I, [delay = $(Gamma(2.0, 1.5))]
    waits, I --> R, [delay = $(Exponential(5.0))]
end
reactions(lower(seir))

# output

4-element Vector{Reaction}:
 b / N, S + I_1 --> E_1 + I_1
 E_to_I_rate1, E_1 --> E_2
 E_to_I_rate2, E_2 --> I_1
 I_to_R_rate1, I_1 --> R
```

**See also**
- [`linear_chain_reactions`](/lib/public#LoweredDistributions.linear_chain_reactions): the stages of one delay, to build a network by hand.
