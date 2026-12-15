@doc raw"""
    LoweredDistributionsCensoredDistributionsExt

Lower a censored delay by lowering the delay inside it.

Censoring is an observation process laid over a delay: interval censoring
rounds the observed time to a window, and primary censoring blurs the start of
the delay.
Neither changes the underlying dynamics, so the lowering is the one of the
inner delay and the censoring is dropped.
The inner delay is taken one layer at a time through `get_dist`, so a modifier
or a truncation wrapped inside is still lowered, or refused, by its own method.
"""
module LoweredDistributionsCensoredDistributionsExt

import LoweredDistributions: lower
using LoweredDistributions: PhaseType
using CensoredDistributions: IntervalCensored, PrimaryCensored, get_dist

const _Censored = Union{IntervalCensored, PrimaryCensored}

"Lower the delay inside a censored distribution, dropping the censoring."
lower(d::_Censored) = lower(get_dist(d))

function lower(d::_Censored, ::Type{PhaseType}; kwargs...)
    return lower(get_dist(d), PhaseType; kwargs...)
end

end # module
