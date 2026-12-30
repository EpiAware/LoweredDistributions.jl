module LoweredDistributionsConvolvedDistributionsExt

# ConvolvedDistributions bridge. A `Convolved` is a sum of independent delays,
# and a sum of independent delays lowers exactly to a phase-type chain — the
# convolution of the components' phase-types is itself a phase-type. So
# `lower(::Convolved)` fits each component to its canonical `PhaseType` (the
# AD-safe form) and folds them in series with `_convolve_phase_types`.
#
# `Difference` and `Product` are not sums of delays — a `Difference` has signed
# support and a `Product` is not a convolution — so neither is phase-type
# representable. Both refuse explicitly rather than return a silent
# moment-matched approximation.

import LoweredDistributions: lower
using LoweredDistributions: PhaseType, PhaseTypeDist, _MAX_STAGES,
    _convolve_phase_types, _StageLaw, _WindowedStages, _occurrence,
    _windowed_cdfs
import ConvolvedDistributions: convolve_pair, convolved_cdf,
    occurrence_probability
using ConvolvedDistributions: AnalyticalSolver, Convolved, Difference, Product
using Distributions: Uniform, components

function _lower_components(c::Convolved; max_phases::Int = _MAX_STAGES)
    return _convolve_phase_types(
        map(
            d -> lower(d, PhaseType; max_phases),
            components(c)
        )
    )
end

@doc raw"""
    lower(c::Convolved)

Lower a `Convolved` (a sum of independent delays) to the `PhaseType` of their
convolution: each component is lowered to its canonical phase-type and the
components are folded in series. Exact — the convolution of phase-types is a
phase-type — and AD-safe, so a component rate differentiates straight through.
"""
lower(c::Convolved) = _lower_components(c)

# The type-stable entry point mirrors `lower(::Distribution, PhaseType)` but
# keeps the exact structural convolution rather than moment-fitting the whole
# `Convolved` as one opaque distribution.
function lower(c::Convolved, ::Type{PhaseType}; max_phases::Int = _MAX_STAGES)
    return _lower_components(c; max_phases)
end

function lower(::Difference)
    throw(
        ArgumentError(
            "a Difference of delays has signed support and is not a " *
                "phase-type; " *
                "LoweredDistributions cannot lower it"
        )
    )
end

function lower(::Product)
    throw(
        ArgumentError(
            "a Product of delays is not a convolution and is not a " *
                "phase-type; " *
                "LoweredDistributions cannot lower it"
        )
    )
end


"The probability that the event occurs, below one for a defective law."
occurrence_probability(d::PhaseTypeDist) = d.occurrence
occurrence_probability(d::_WindowedStages) = _occurrence(d)

# A time spent in stages that starts at some point of a uniform window, as for
# a delay known by its day, has a closed form.
convolve_pair(d::_StageLaw, window::Uniform) =
    _WindowedStages(d, window.a, window.b - window.a)
convolve_pair(window::Uniform, d::_StageLaw) = convolve_pair(d, window)

# A series of days shares its matrix exponentials.
function convolved_cdf(
        ::Convolved, parts::Tuple{_StageLaw, Uniform},
        xs::AbstractVector{<:Real}, ::AnalyticalSolver
    )
    return _windowed_cdfs(convolve_pair(parts...), xs)
end
function convolved_cdf(
        ::Convolved, parts::Tuple{Uniform, _StageLaw},
        xs::AbstractVector{<:Real}, ::AnalyticalSolver
    )
    return _windowed_cdfs(convolve_pair(parts...), xs)
end

end # module
