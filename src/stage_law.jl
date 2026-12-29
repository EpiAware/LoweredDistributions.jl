# The time spent in stages, shared by `PhaseTypeDist` and `MatrixExponential`.
#
# Both have the density `α' exp(S t) w` and the survival `α' exp(S t) g`, with
# `g = (-S)^-1 w`. A phase type has the exit rates for `w`, so `g` is one in
# every stage.

const _StageLaw = Union{PhaseTypeDist, MatrixExponential}

# A stage at the lowest rate never ends, so its rates are read as zero. With
# weight on such a stage the norm has no limit, and the density is zero too.
_stages(d::PhaseTypeDist) = d.pt.α, _or_never.(d.pt.S)
_stages(d::MatrixExponential) = d.α, _or_never.(d.S)
_written(d::PhaseTypeDist) = d.pt.α, d.pt.S
_written(d::MatrixExponential) = d.α, d.S

_density_weights(d::PhaseTypeDist) = _exits(last(_stages(d)))
_density_weights(d::MatrixExponential) = _or_never.(d.v ./ d.norm)

_survival_weights(d::PhaseTypeDist) = ones(eltype(d.pt.S), length(d.pt.α))
_survival_weights(d::MatrixExponential) = _solve(-d.S, d.v) ./ d.norm

_occurrence(d::PhaseTypeDist) = d.occurrence
_occurrence(d::MatrixExponential) = one(d.norm)

function Distributions.pdf(d::_StageLaw, t::Real)
    (t < 0 || t == Inf) && return zero(float(t))
    return _occurrence(d) * _at_stage(_stage_value, d, _density_weights(d), t)
end

# Taken in log space so the right tail, where the density underflows, stays
# finite.
function Distributions.logpdf(d::_StageLaw, t::Real)
    (t < 0 || t == Inf) && return oftype(float(t), -Inf)
    return log(_occurrence(d)) +
        _at_stage(_stage_logvalue, d, _density_weights(d), t)
end

function Distributions.ccdf(d::_StageLaw, t::Real)
    t < 0 && return one(float(t))
    p = _occurrence(d)
    t == Inf && return one(p) - p
    return one(p) - p + p * _at_stage(_stage_value, d, _survival_weights(d), t)
end

# The log survival is taken in log space where the event is certain, so the
# right tail stays finite.
function Distributions.logccdf(d::_StageLaw, t::Real)
    t < 0 && return zero(float(t))
    p = _occurrence(d)
    t == Inf && return log1p(-p)
    p < 1 && return log(Distributions.ccdf(d, t))
    return _at_stage(_stage_logvalue, d, _survival_weights(d), t)
end

# `α' exp(S t) v` and its log. Both look at the values, to refuse a stage too
# short for the exponential and to give a density of zero its log.
function _at_stage(f::F, d::_StageLaw, v, t::Real) where {F}
    α, S = _stages(d)
    T = promote_type(Distributions.partype(d), typeof(t))
    return _chosen_again(T, f, α, S, v, t)
end
function _stage_value(α, S, v, t::Real)
    _cannot_reach(α, S, v) && return zero(sum(α .* v) * float(t))
    return sum(α .* (matrix_exp(_together(S, t)) * v))
end
function _stage_logvalue(α, S, v, t::Real)
    E, logscale = matrix_exp_scaled(_together(S, t))
    value = sum(α .* (E * v))
    # Every rate nearby gives zero too, so there is no slope to lose. When the
    # stages are all long over, the scaled exponential itself underflows and
    # comes out as `NaN`.
    x = primal(value)
    (iszero(x) || isnan(x)) && return oftype(value + logscale, -Inf)
    return log(value) + logscale
end

# `1 - ccdf` would lose the left tail, and so does `-(exp(S t) - I)` when the
# cdf is small against its largest term. A small cdf is therefore summed over
# the number of jumps, where every term is positive.
function Distributions.cdf(d::_StageLaw, t::Real)
    t < 0 && return zero(float(t))
    p = _occurrence(d)
    t == Inf && return float(p)
    α, S = _stages(d)
    T = promote_type(Distributions.partype(d), typeof(t))
    return p * _chosen_again(
        T, _stage_cdf, α, S, _density_weights(d), _survival_weights(d), t
    )
end
function _stage_cdf(α, S, w, g, t::Real)
    _cannot_reach(α, S, w) && return zero(sum(α .* w) * float(t))
    jumps = _fastest_exit(S) * t
    jumps <= 1 && return _cdf_series(α, S, w, t)
    value = -sum(α .* (matrix_expm1(_together(S, t)) * g))
    return value < 1.0e-3 && jumps <= 500 ? _cdf_series(α, S, w, t) : value
end

# `f(args...)`, for an `f` that chooses how to work from the values it is given.
# A compiled ReverseDiff tape keeps the choices made when it was recorded, so
# for a tracked number type `T` the extension records the whole call as one
# instruction, and the choice is made again on each replay.
_chosen_again(::Type, f::F, args::Vararg{Any, N}) where {F, N} = f(args...)

_fastest_exit(S) = maximum(-S[i, i] for i in axes(S, 1))

# Watch the chain at the ticks of a Poisson clock of rate `q`, its fastest exit
# rate. With `P = I + S / q`, the cdf is
# `Σ_k P(k ticks by t) Σ_{j < k} α' P^j w / q`.
function _cdf_series(α, S, w, t::Real)
    q = _fastest_exit(S)
    w = w ./ q
    ticks = exp(-q * t)
    reached = zero(sum(α .* w))
    total = zero(ticks * reached)
    stages = length(α)
    for k in 1:(stages + 2000)
        ticks = ticks * (q * t) / k
        reached += sum(α .* w)
        total += ticks * reached
        k > max(stages, q * t) && ticks <= eps(Float64) * total && break
        w = w + S * w ./ q
    end
    return total
end

Distributions.logcdf(d::_StageLaw, t::Real) =
    _log_chance(Distributions.cdf(d, t))

# The log of a chance. A chance of zero stays zero for rates nearby, so its log
# has no slope, where that of `log` would be `NaN`.
_log_chance(p::Real) = _chosen_again(typeof(float(p)), _log_of, p)
_log_of(p::Real) = iszero(primal(p)) ? oftype(float(p), -Inf) : log(p)

# The cdf only reaches the probability that the event occurs in the limit.
function Distributions.quantile(d::_StageLaw, u::Real)
    _occurrence(d) <= u <= 1 && return Inf
    average = Statistics.mean(d)
    isfinite(primal(average)) && return _bisect_quantile(d, u, average)
    # Some stage never ends, so the cdf may stop below `u`.
    Distributions.cdf(d, 1.0e200) < u && return Inf
    return _bisect_quantile(d, u, one(average))
end

# `E[T] = α' (-S)^-1 g` and `E[T^2] = 2 α' (-S)^-2 g`.
function _stage_moments(d::_StageLaw)
    α, S = _written(d)
    g1 = _solve(-S, _survival_weights(d))
    m1 = sum(α .* g1)
    _is_never(inv(m1)) && return oftype(m1, Inf), oftype(m1, Inf)
    m2 = 2 * sum(α .* _solve(-S, g1))
    return m1, m2 - m1^2
end

Statistics.mean(d::_StageLaw) = first(_stage_moments(d))
Statistics.var(d::_StageLaw) = last(_stage_moments(d))

# Whether a stage that never ends stops every path from the start `α` to a stage
# with weight in `v`. The chance is then zero whatever the other rates are.
# Returned as a constant, it passes no slope back: the log of a chance of zero
# has an infinite one, which the rules of the exponential do not take.
function _cannot_reach(α, S, v)
    stages = axes(S, 1)
    any(i -> iszero(primal(S[i, i])), stages) || return false
    reached = [primal(α[i]) > 0 for i in stages]
    for _ in stages, i in stages, j in stages
        reached[i] && primal(S[i, j]) > 0 && (reached[j] = true)
    end
    return !any(i -> reached[i] && primal(v[i]) > 0, stages)
end

# `S t`, for its exponential. The pinned EpiAwareADTools loses the slowest rate
# to rounding when another is far faster, which gives a wrong number and not a
# rough one: the error in the log of the result is about the fastest rate times
# `t` in units of `eps()`. It is an error here once that is past the sixth
# digit. `matrix_expm1` keeps the slow rate, but its derivative rules in that
# version do not. Later versions keep it in both, so this can go with the pin.
function _together(S::AbstractMatrix, t::Real)
    slowest, fastest = Inf, 0.0
    for i in axes(S, 1)
        rate = Float64(abs(primal(S[i, i])))
        iszero(rate) && continue
        slowest, fastest = min(slowest, rate), max(fastest, rate)
    end
    time = Float64(primal(t))
    lost = eps() * fastest * time > 1.0e-6 * max(1.0, slowest * time)
    lost && _throw_short_stage(slowest, fastest, time)
    return S .* t
end
@noinline function _throw_short_stage(slowest, fastest, time)
    throw(
        ArgumentError(
            "one stage is far shorter than the rest: the mean times in the " *
                "stages run from $(inv(fastest)) to $(inv(slowest)), too far " *
                "apart to work out the chances at time $time. Leave the " *
                "short stage out, or keep its mean time away from zero"
        )
    )
end
