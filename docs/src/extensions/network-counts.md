# [Catalyst + ComposableRecurrences extension](@id extension-network-counts)

`LoweredDistributionsNetworkCountsExt` is loaded automatically when Catalyst, ComposableRecurrences, ComposedDistributions and ConvolvedDistributions are available alongside LoweredDistributions.
ConvolvedDistributions comes with ComposedDistributions.

## Scope

With it, [`lower`](@ref) turns a Catalyst network with delays into the expected number of people who enter each species on each day.
The delays need CensoredDistributions, which gives the chance that a delay lasts each number of days.
[Catalyst: the reaction-network view](@ref backend-catalyst) shows daily infections and admissions from one network.

## Public API

The method is `lower(network, Expectation)`, whose docstring is on the page of the [Catalyst extension](@ref extension-catalyst).
