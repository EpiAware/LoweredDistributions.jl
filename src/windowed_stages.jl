# A time spent in stages plus a uniform window, as when only the day on which
# a delay started is known.
#
# The window `[a, b]` has width `w`, and `y` is the time since `a`. While the
# window is open the cdf is a double integral of `exp(S s)`. Once it has closed
# the law is again a time spent in stages, which starts from `α' A` with `A`
# the mean of `exp(S s)` over the window:
#
#   cdf(y) = α' B(y) e / w                              for y ≤ w
#   cdf(y) = cdf(w) + α' A J(y - w) e                   for y > w
#   ccdf(y) = α' A P(y - w) g                           for y > w
#
# where `P(h) = exp(S h)`, `J(h)` is the integral of `P` to `h`, `B(h)` the
# integral of `J`, `e` the density weights and `g` the survival weights. Every
# term is positive, so a small cdf or survival keeps its digits. A cdf above a
# half is one less the survival, which stops rounding from passing one.

struct _WindowedStages{D <: _StageLaw, T <: Real} <:
    ContinuousUnivariateDistribution
    delay::D
    from::T
    width::T
end

# `P(h) - I`, `J(h)` and `B(h)`: the first row of blocks in one exponential.
# Taking the identity off keeps the digits of a slow rate next to a faster one.
function _stage_integrals(S, h)
    k = size(S, 1)
    T = promote_type(eltype(S), typeof(h), Float64)
    A = _together(S, h)
    function entry(i, j)
        i <= k && j <= k && return T(A[i, j])
        return j == i + k ? T(h) : zero(T)
    end
    E = matrix_expm1(T[entry(i, j) for i in 1:(3k), j in 1:(3k)])
    block(m) = E[1:k, (m * k + 1):((m + 1) * k)]
    return block(0), block(1), block(2)
end

_weighted(r, M, v) = sum(r .* (M * v))
_through(r, M) = [sum(r .* M[:, j]) for j in axes(M, 2)]
_moved(r, D) = r .+ _through(r, D)

# The cdf when the window closes, and the weights of the stages at that time.
function _at_close(α, S, e, w)
    _, J, B = _stage_integrals(S, w)
    return _weighted(α, B, e) / w, _through(α, J) ./ w
end

# `log(r' exp(S h) v)`. The change over `h` keeps a slow rate next to a much
# faster one, and is right to rounding on the scale of `v`. A value far below
# that scale is the exponential's own, which keeps its digits.
function _log_after(r, S, h, v)
    value = sum(r .* v) + _weighted(r, matrix_expm1(_together(S, h)), v)
    primal(value) > 1.0e-6 * primal(sum(r) * maximum(v)) && return log(value)
    return _stage_logvalue(r, S, v, h)
end

function _windowed_cdf(α, S, e, g, y, w)
    _cannot_reach(α, S, e) && return zero(sum(α .* e) * y / w)
    if y <= w
        _, _, B = _stage_integrals(S, y)
        return _weighted(α, B, e) / w
    end
    closed, r = _at_close(α, S, e, w)
    D, J, _ = _stage_integrals(S, y - w)
    value = closed + _weighted(r, J, e)
    return primal(value) > 0.5 ? 1 - sum(_moved(r, D) .* g) : value
end

function _windowed_ccdf(α, S, e, g, y, w)
    y <= w && return 1 - _windowed_cdf(α, S, e, g, y, w)
    _, r = _at_close(α, S, e, w)
    return exp(_log_after(r, S, y - w, g))
end

function _windowed_pdf(α, S, e, g, y, w)
    _cannot_reach(α, S, e) && return zero(sum(α .* e) * y / w)
    if y <= w
        _, J, _ = _stage_integrals(S, y)
        return _weighted(α, J, e) / w
    end
    _, r = _at_close(α, S, e, w)
    return exp(_log_after(r, S, y - w, e))
end

# The logs of the survival and of the density once the window has closed, which
# stay finite where the numbers themselves underflow.
function _windowed_log_tail(α, S, e, v, y, w)
    _, r = _at_close(α, S, e, w)
    return _log_after(r, S, y - w, v)
end

# `f` of a windowed law at `x`, for an event that is certain. A compiled tape
# keeps the side of the window it was recorded on, so with a fitted window the
# call is made again on each replay.
function _of_window(f::F, d::_WindowedStages, x::Real) where {F}
    α, S = _stages(d.delay)
    T = promote_type(typeof(x), typeof(d.width))
    return _chosen_again(
        T, f, α, S, _density_weights(d.delay), _survival_weights(d.delay),
        x - d.from, d.width
    )
end
_has_closed(d::_WindowedStages, x) = primal(x - d.from) > primal(d.width)

Base.minimum(d::_WindowedStages) = d.from
Base.maximum(::_WindowedStages) = Inf
Distributions.insupport(d::_WindowedStages, x::Real) = x >= d.from
Distributions.params(d::_WindowedStages) =
    (Distributions.params(d.delay)..., d.from, d.width)
function Distributions.partype(d::_WindowedStages)
    return promote_type(
        Distributions.partype(d.delay), typeof(d.from), typeof(d.width)
    )
end
_occurrence(d::_WindowedStages) = _occurrence(d.delay)

function Distributions.cdf(d::_WindowedStages, x::Real)
    x <= d.from && return zero(_number(d, x))
    x == Inf && return convert(_number(d, x), _occurrence(d))
    return _occurrence(d) * _of_window(_windowed_cdf, d, x)
end
function Distributions.ccdf(d::_WindowedStages, x::Real)
    x <= d.from && return one(_number(d, x))
    p = _occurrence(d)
    x == Inf && return convert(_number(d, x), one(p) - p)
    return one(p) - p + p * _of_window(_windowed_ccdf, d, x)
end
function Distributions.pdf(d::_WindowedStages, x::Real)
    (x < d.from || x == Inf) && return zero(_number(d, x))
    return _occurrence(d) * _of_window(_windowed_pdf, d, x)
end
_number(d, x) = promote_type(Distributions.partype(d), typeof(float(x)))

function Distributions.logcdf(d::_WindowedStages, x::Real)
    value = Distributions.cdf(d, x)
    return primal(value) > 0.5 ? log1p(-Distributions.ccdf(d, x)) :
        _log_chance(value)
end
function Distributions.logccdf(d::_WindowedStages, x::Real)
    value = Distributions.ccdf(d, x)
    primal(value) > 0.5 && return log1p(-Distributions.cdf(d, x))
    _occurrence(d) == 1 && x < Inf && _has_closed(d, x) || return log(value)
    return _log_tail(d, x, _survival_weights(d.delay))
end
function Distributions.logpdf(d::_WindowedStages, x::Real)
    x < Inf && _has_closed(d, x) || return _log_chance(Distributions.pdf(d, x))
    return log(_occurrence(d)) + _log_tail(d, x, _density_weights(d.delay))
end
function _log_tail(d, x, v)
    α, S = _stages(d.delay)
    T = promote_type(typeof(x), typeof(d.width))
    return _chosen_again(
        T, _windowed_log_tail, α, S, _density_weights(d.delay), v, x - d.from,
        d.width
    )
end

Statistics.mean(d::_WindowedStages) = mean(d.delay) + d.from + d.width / 2
Statistics.var(d::_WindowedStages) = var(d.delay) + d.width^2 / 12
Distributions.quantile(d::_WindowedStages, u::Real) =
    _occurrence(d) <= u <= 1 ? Inf : u == 0 ? float(d.from) :
    _bisect_quantile(d, u, Statistics.mean(d))
Base.rand(rng::AbstractRNG, d::_WindowedStages) =
    rand(rng, d.delay) + d.from + d.width * rand(rng)

# The cdf at each of `xs`. Points an equal step apart, such as days, share one
# exponential for the step, and a step as long as the window shares its own.
function _windowed_cdfs(d::_WindowedStages, xs::AbstractVector{<:Real})
    # A tape would keep the order of fitted times.
    _all_plain(xs, d.from, d.width) ||
        return [Distributions.cdf(d, x) for x in xs]
    α, S = _stages(d.delay)
    e, g = _density_weights(d.delay), _survival_weights(d.delay)
    _cannot_reach(α, S, e) && return zeros(_number(d, zero(eltype(xs))), length(xs))
    w, p = d.width, _occurrence(d)
    D, J, B = _stage_integrals(S, w)
    closed, start = _weighted(α, B, e) / w, _through(α, J) ./ w
    out = Vector{_number(d, zero(eltype(xs)))}(undef, length(xs))
    # The cdf and the weights of the stages at the time `at`, and the last step.
    value, r, at, step = closed, start, d.from + w, w
    for i in eachindex(xs, out)
        x = xs[i]
        if !(d.from + w <= x < Inf)
            out[i] = Distributions.cdf(d, x)
            continue
        end
        if x < at
            value, r, at = closed, start, d.from + w
        end
        if x > at
            if x - at != step
                step = x - at
                D, J, _ = _stage_integrals(S, step)
            end
            value += _weighted(r, J, e)
            r = _moved(r, D)
            at = x
        end
        out[i] = p * (primal(value) > 0.5 ? 1 - sum(r .* g) : value)
    end
    return out
end

const _Plain = Union{AbstractFloat, Integer, Rational}
_all_plain(::AbstractVector{<:_Plain}, ::_Plain, ::_Plain) = true
_all_plain(xs, from, width) = false
