# ModifiedDistributions x LoweredDistributions
#
# `lower` for ModifiedDistributions' modifier leaves, hosted here because the
# generator knowledge belongs to LoweredDistributions.
# A modifier bears either dynamics (it lowers) or observation (it is refused
# with an `ArgumentError` rather than silently approximated).
#
#   - Lowers: `Affine` with `shift = 0`, and `Modified` on an `Exponential` leaf
#     under a log or identity link. `thin` lowers to a `CTMC` with a `:noevent`
#     absorbing state.
#   - Refused: `Weighted` (the weight is part of what was declared and a
#     lowering would drop it; lower the inner law), `Affine` with a shift,
#     `cumulative` and `series_transform`, `Modified` on a non-Exponential leaf
#     or under another link.
#
# Function owner: LoweredDistributions. Type owner: ModifiedDistributions.
module LoweredDistributionsModifiedDistributionsExt

import LoweredDistributions
import LoweredDistributions: lower
import ModifiedDistributions: shift_effect
using LoweredDistributions: _as_ctmc, _in_range, _thinned, CTMC, PiecewiseCTMC,
    ErlangChain, Coxian, PhaseType, ChainStage
using ModifiedDistributions: Affine, Weighted, Transformed, Modified,
    PiecewiseEffect, ThinOp, CumulativeOp, LogLink, IdentityLink,
    get_dist, get_scale, get_shift, get_effect,
    get_link, get_op, get_factor, is_defective
using Distributions: Exponential, scale

# A thinned leaf, or one wrapping it, is a defective law, as is a hazard
# modification that leaves mass at infinity.
LoweredDistributions._is_defective(d::Modified) = is_defective(d)
function LoweredDistributions._is_defective(d::Transformed)
    op = get_op(d)
    return op isa ThinOp && get_factor(d) < 1 ||
        LoweredDistributions._is_defective(get_dist(d))
end
function LoweredDistributions._is_defective(d::Union{Affine, Weighted})
    return LoweredDistributions._is_defective(get_dist(d))
end

# --- Affine: positive rescaling divides every rate --------------------------

# `Y = scale · X + shift`. A pure positive rescaling (`shift = 0`) maps onto the
# lowered representation exactly: a phase-type is closed under time-scaling, so
# multiplying the holding times by `scale` divides every transition rate by
# `scale`. A non-zero `shift` adds a deterministic delay, which no finite
# Markov chain reproduces, so it is refused rather than mis-lowered.
function _check_unshifted(d::Affine)
    iszero(get_shift(d)) || throw(
        ArgumentError(
            "lowering an affine transform is exact only for a pure positive " *
                "rescaling (shift = 0). A deterministic shift adds a fixed " *
                "delay, " *
                "which is not phase-type — no finite Markov chain has a " *
                "deterministic " *
                "holding time. Got shift = $(get_shift(d)). " *
                "Erlang-approximate the " *
                "shift explicitly if an approximation is acceptable."
        )
    )
    return d
end

function lower(d::Affine)
    _check_unshifted(d)
    return _rescale_rates(lower(get_dist(d)), get_scale(d))
end

function lower(d::Affine, ::Type{PhaseType}; kwargs...)
    _check_unshifted(d)
    inner = lower(get_dist(d), PhaseType; kwargs...)
    return _rescale_rates(inner, _in_range(get_scale(d)))
end

# Divide every transition rate of a lowering by `s > 0` (stretch holding times
# by `s`). Each concrete representation keeps its type so a downstream backend
# (e.g. the Catalyst reaction-network bridge) still sees the same structure.
_rescale_rates(l::CTMC, s::Real) = CTMC(l.states, l.Q ./ s, l.init)

function _rescale_rates(l::ErlangChain, s::Real)
    return ErlangChain(
        [
            ChainStage(st.name, st.rate / s, st.stages)
                for st in l.stages
        ]
    )
end

_rescale_rates(l::Coxian, s::Real) = Coxian(l.rates ./ s, l.probs)

_rescale_rates(l::PhaseType, s::Real) = PhaseType(l.α, l.S ./ s)

function _rescale_rates(l::PiecewiseCTMC, s::Real)
    chain = _rescale_rates(l.chain, s)
    return PiecewiseCTMC(chain, l.breaks .* s, l.multipliers)
end

# --- Weighted: refused, so the weight is never dropped silently --------------

lower(d::Transformed, ::Type{PhaseType}; kwargs...) = PhaseType(lower(d))

function lower(d::Weighted)
    throw(
        ArgumentError(
            "cannot lower a Weighted distribution: the weight is part of " *
                "what " *
                "was declared and a lowering would drop it. Lower the inner " *
                "law " *
                "with `lower(get_dist(d))` if the delay alone is what is " *
                "wanted."
        )
    )
end

lower(d::Weighted, ::Type{PhaseType}; kwargs...) = lower(d)

# --- Transformed: forward series ops ----------------------------------------

# `thin(d, p)` is a competing-risk split: probability `p` into the event chain
# and `1 - p` into an absorbing `:noevent` state, so it lowers to a `CTMC` with
# an initial distribution. `cumulative` (a running sum) and a general
# `series_transform` map act on a count series and have no rate-structure image.
function lower(d::Transformed)
    op = get_op(d)
    if op isa ThinOp
        return _thinned(_as_ctmc(lower(get_dist(d))), get_factor(d))
    elseif op isa CumulativeOp
        throw(
            ArgumentError(
                "cumulative() accumulates a downstream count series; a " *
                    "running " *
                    "sum is a series operation with no rate-structure " *
                    "image, so it " *
                    "does not lower to a dynamical system."
            )
        )
    else
        throw(
            ArgumentError(
                "series_transform carries an arbitrary series map " *
                    "($(typeof(op))); " *
                    "an arbitrary map of a count series has no " *
                    "rate-structure image, " *
                    "so it does not lower to a dynamical system."
            )
        )
    end
end

# --- Modified: exact only on a constant-hazard Exponential leaf --------------

# A hazard modification `h*(t) = g⁻¹(g(h(t)) + effect)` is exact rate-scaling
# only when the base hazard `h` is constant, i.e. the leaf is an Exponential.
# There the modified leaf is again an Exponential and lowers exactly:
#
#   - log link (proportional hazards): `h* = exp(effect) · λ`, so the modified
#     leaf is `Exponential(θ · exp(-effect))`;
#   - identity link (additive hazards): `h* = λ + effect` (the constructor
#     refuses a negative effect that makes the law defective), the modified
#     leaf is `Exponential(1 / (λ + effect))`.
#
# On any non-Exponential leaf the base hazard varies with time, so the modified
# object is not phase-type (it would need time-varying rates); that is refused.
# A logit (or any non-log/identity) link is discrete-time / needs numeric
# integration and has no CTMC image.
function lower(d::Modified)
    get_effect(d) isa PiecewiseEffect && return _piecewise_ctmc(d)
    return lower(_hazard_modified_exponential(d))
end

function lower(d::Modified, ::Type{PhaseType}; kwargs...)
    return lower(_hazard_modified_exponential(d), PhaseType; kwargs...)
end

# A piecewise-constant proportional hazard on an exponential base is exact: the
# rate is the base rate times the multiplier on each interval. On any other
# base, scaling the sub-generator per interval changes the time scale, not the
# hazard, so it is refused.
function _piecewise_ctmc(d::Modified)
    inner = get_dist(d)
    inner isa Exponential || throw(
        ArgumentError(
            "lowering a piecewise hazard is exact only on an Exponential " *
                "base. " *
                "Got a $(typeof(inner)) base: scaling its sub-generator on " *
                "each " *
                "interval would change the time scale (hazard m h(m t)), " *
                "not the " *
                "proportional hazard (m h(t)), so it is refused."
        )
    )
    effect = get_effect(d)
    return PiecewiseCTMC(lower(inner), effect.breaks, effect.multipliers)
end

function _hazard_modified_exponential(d::Modified)
    inner = get_dist(d)
    inner isa Exponential || throw(
        ArgumentError(
            "lowering a Modified (hazard-modified) distribution is exact " *
                "only on " *
                "a constant-hazard Exponential leaf: proportional/additive " *
                "hazards " *
                "are exact rate-scaling only when the base hazard is " *
                "constant. Got a " *
                "$(typeof(inner)) leaf, whose hazard varies with time, so " *
                "the " *
                "modified object is not phase-type (it would need " *
                "time-varying " *
                "rates). Refusing rather than mis-lowering."
        )
    )
    effect = get_effect(d)
    effect isa Real || throw(
        ArgumentError(
            "lowering a Modified needs a constant hazard effect; got a " *
                "$(typeof(effect)) (a function or piecewise effect, as in " *
                "gate), " *
                "which has no time-homogeneous rate-structure image."
        )
    )
    is_defective(d) && throw(
        ArgumentError(
            "lowering a defective Modified (the event does not occur with " *
                "probability one) needs a NoEvent absorbing sink, which " *
                "LoweredDistributions does not yet expose."
        )
    )
    link = get_link(d)
    θ = scale(inner)
    if link === LogLink
        return Exponential(θ * exp(-effect))
    elseif link === IdentityLink
        return Exponential(inv(inv(θ) + effect))
    else
        throw(
            ArgumentError(
                "lowering a Modified under a $(link) link is not supported: " *
                    "only " *
                    "the log (proportional-hazards) and identity " *
                    "(additive-hazards) " *
                    "links have a rate-structure image. A logit link is " *
                    "discrete-time " *
                    "and other links need numeric cumulative-hazard " *
                    "integration, so " *
                    "neither lowers to a CTMC."
            )
        )
    end
end

# The chain seen from calendar time `s`: the changes at or before `s` are in
# the past, so they are dropped, and the chain starts from the multiplier in
# force at `s`. A change at `s` itself is already in force.
# The constructor stays strict about non-positive breaks.
# This is the one step that removes them.
function shift_effect(m::PiecewiseCTMC, s::Real)
    s >= 0 || throw(
        ArgumentError(
            "the origin must be non-negative; got $s. Shifting to an earlier " *
                "time would add changes the chain does not carry."
        )
    )
    past = count(<=(s), m.breaks)
    return PiecewiseCTMC(
        m.chain, m.breaks[(past + 1):end] .- s, m.multipliers[(past + 1):end]
    )
end

end # module
