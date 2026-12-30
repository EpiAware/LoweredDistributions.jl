# Catalyst + ComposableRecurrences extension

`LoweredDistributionsNetworkCountsExt` is loaded automatically when Catalyst, CensoredDistributions, ComposableRecurrences, ComposedDistributions and ConvolvedDistributions are available alongside LoweredDistributions. ConvolvedDistributions comes with ComposedDistributions, so there is no need to load it.

## Scope

With it, [`lower`](/lib/public#LoweredDistributions.lower) turns a Catalyst network with delays into the expected number of people who enter each species on each day. CensoredDistributions gives the chance that a delay lasts each number of days. [Catalyst: the reaction-network view](/tutorials/backend-catalyst#backend-catalyst) shows daily infections and admissions from one network.

## Public API

The method is `lower(network, Expectation)`, whose docstring is on the page of the [Catalyst extension](/extensions/catalyst#extension-catalyst).
