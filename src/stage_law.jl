# The time spent in stages, shared by `PhaseTypeDist` and `MatrixExponential`.
#
# Both have the density `α' exp(S t) w` and the survival `α' exp(S t) g`, with
# `g = (-S)^-1 w`. A phase type has the exit rates for `w`, so `g` is one in
# every stage.

const _StageLaw = Union{PhaseTypeDist, MatrixExponential}

_stages(d::PhaseTypeDist) = d.pt.α, d.pt.S
_stages(d::MatrixExponential) = d.α, d.S

_density_weights(d::PhaseTypeDist) = _exits(d.pt.S)
_density_weights(d::MatrixExponential) = d.v ./ d.norm

_survival_weights(d::PhaseTypeDist) = ones(eltype(d.pt.S), length(d.pt.α))
_survival_weights(d::MatrixExponential) = _solve(-d.S, d.v) ./ d.norm

_occurrence(d::PhaseTypeDist) = d.occurrence
_occurrence(d::MatrixExponential) = one(d.norm)

function Distributions.pdf(d::_StageLaw, t::Real)
    (t < 0 || t == Inf) && return zero(float(t))
    α, S = _stages(d)
    return _occurrence(d) *
        sum(α .* (matrix_exp(S .* t) * _density_weights(d)))
end

# Taken in log space so the right tail, where the density underflows, stays
# finite.
function Distributions.logpdf(d::_StageLaw, t::Real)
    (t < 0 || t == Inf) && return oftype(float(t), -Inf)
    α, S = _stages(d)
    E, logscale = matrix_exp_scaled(S .* t)
    dens = sum(α .* (E * _density_weights(d)))
    return log(_occurrence(d)) + log(dens) + logscale
end

function Distributions.ccdf(d::_StageLaw, t::Real)
    t < 0 && return one(float(t))
    p = _occurrence(d)
    t == Inf && return one(p) - p
    α, S = _stages(d)
    return one(p) - p +
        p * sum(α .* (matrix_exp(S .* t) * _survival_weights(d)))
end

# The log survival is taken in log space where the event is certain, so the
# right tail stays finite.
function Distributions.logccdf(d::_StageLaw, t::Real)
    t < 0 && return zero(float(t))
    p = _occurrence(d)
    t == Inf && return log1p(-p)
    p < 1 && return log(Distributions.ccdf(d, t))
    α, S = _stages(d)
    E, logscale = matrix_exp_scaled(S .* t)
    return log(sum(α .* (E * _survival_weights(d)))) + logscale
end

# `1 - ccdf` would lose the left tail, and so does `-(exp(S t) - I)` when the
# cdf is small against its largest term. A small cdf is therefore summed over
# the number of jumps, where every term is positive.
function Distributions.cdf(d::_StageLaw, t::Real)
    t < 0 && return zero(float(t))
    p = _occurrence(d)
    t == Inf && return float(p)
    α, S = _stages(d)
    jumps = _fastest_exit(S) * t
    jumps <= 1 && return p * _cdf_series(α, S, _density_weights(d), t)
    value = -sum(α .* (matrix_expm1(S .* t) * _survival_weights(d)))
    if value < 1.0e-3 && jumps <= 500
        value = _cdf_series(α, S, _density_weights(d), t)
    end
    return p * value
end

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

# The cdf only reaches the probability that the event occurs in the limit.
function Distributions.quantile(d::_StageLaw, u::Real)
    _occurrence(d) <= u <= 1 && return Inf
    return _bisect_quantile(d, u, Statistics.mean(d))
end

# `E[T] = α' (-S)^-1 g` and `E[T^2] = 2 α' (-S)^-2 g`.
function _stage_moments(d::_StageLaw)
    α, S = _stages(d)
    g1 = _solve(-S, _survival_weights(d))
    m1 = sum(α .* g1)
    m2 = 2 * sum(α .* _solve(-S, g1))
    return m1, m2 - m1^2
end

Statistics.mean(d::_StageLaw) = first(_stage_moments(d))
Statistics.var(d::_StageLaw) = last(_stage_moments(d))
