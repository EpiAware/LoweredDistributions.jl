# PACKAGE-OWNED — scaffold writes this once and never overwrites it.
#
# AD-fixture registry implementing the EpiAwarePackageTools `ADRegistry`
# contract. Five scenarios cover the differentiated lowering paths:
#
#   - `ctmc_builder`: rebuilds a CTMC via `ctmc(specs...)` (the heterogeneous
#     Pair-vararg spec parser) each call, then differentiates
#     `transition_probability` through it. Known-broken on Enzyme (forward AND
#     reverse) — an upstream Enzyme compiler limitation on that builder, not on
#     the matrix exponential (see `matrix_exp_direct` below).
#   - `matrix_exp_direct`: the SAME `transition_probability`/`_matrix_exp`
#     kernel, but with `Q` assembled as a plain typed array literal (no
#     `ctmc(specs...)` call). Clean on every backend, including Enzyme — this
#     isolates the Enzyme break to the builder's spec parsing, confirming the
#     locked design's "BLAS matrix exponential differentiates fine" claim.
#   - `phase_type_hyperexponential`: the over-dispersed (c² > 1) two-moment
#     fit, pure smooth arithmetic (no rounding/branching on the AD parameter),
#     clean on every backend.
#   - `ode_survival`: differentiates a distribution's scale parameter THROUGH
#     `lower` -> `ode_problem` -> an actual fixed-step `Tsit5` solve, back out
#     to the survival probability at a fixed time. Clean on every backend: the
#     SciMLBase extension supplies the solve's adjoint (see
#     `LoweredDistributionsSciMLBaseExt`).
#   - `ode_survival_direct`: the identical ODE solve, built from a
#     hand-constructed, fixed-type `PhaseType` instead of through `lower`.
#     The solution is read with `Array(sol)`, the spelling that works for the
#     `ODESolution` and for the array ReverseDiff returns from a solve.
#
#   - `adaptive_survival` / `adaptive_erlang_int` /
# `adaptive_erlang_noninteger`:
#     the same survival read off one-argument `lower(dist)`, with no ODE solve
#     in the way, on both sides of the `c²` branch (`Gamma(0.5)`
# hyperexponential,
#     `Gamma(3.0)` and `Gamma(2.5)` Erlang). Each uses a fixed (literal) shape —
#     the fitting invariant that the phase count is fixed structure — so the
#     value branch is decided at compile time and `lower(dist)` folds to a
# single
#     concrete type. Clean on every backend, Enzyme forward and reverse
# included:
#     `ChainStage` now carries its rate's element type through `Coxian` to the
#     canonical `(α, S)`, so the `c² ≤ 1` Erlang path takes an AD
#     dual, and `lower`'s hyperexponential arm returns a concrete `PhaseType`
#     directly (no `phase_type` `Union` leak), so the `c² > 1` path no longer
#     trips Enzyme's type analysis.
#   - `composed_scalar` / `composed_joint`: the composer methods of `lower`
#     (the ComposedDistributions extension), which had no AD coverage at all
#     before the `Float64` hard-cast went
#     unnoticed. `composed_scalar` folds a `resolve` and a `compete` through a
#     `sequential` into one phase-type and reads its survival, so the series,
#     mixture and competing-risks assemblers are all on the differentiated
#     path; `composed_joint` differentiates `transition_probability` through
#     the joint CTMCs `parallel` and `choose` lower to.
#   - `canonical_erlang` / `canonical_h2`: the same survival through
#     `lower(dist, PhaseType)`, the unconditionally type-stable canonical
#     lowering (concrete whatever the value, so it does not rely on the branch
#     folding), on both sides of the `c²` branch. Clean on every backend.
#
# The Erlang path (`c² ≤ 1`) is differentiated here, through
# `adaptive_erlang_*`: `ChainStage` is parametric on its rate, so `lower(dist)`
# on that branch carries an AD dual. Differentiating `lower(dist)` still needs
# the structural parameter (the Gamma shape / phase count) held fixed — a
# runtime-varying shape leaves a genuine `Union` that Enzyme cannot analyse,
# which is inherent (a discrete phase count is not differentiable) and is what
# `lower(dist, PhaseType; phases = k)` exists for.
module ADFixtures

# Skip precompilation so overlapping Mooncake extension rules across older
# registered deps (during benchmark comparison against `main`) do not fail
# module loading with "Method overwriting is not permitted during Module
# precompilation". Negligible cost — only loaded by AD tests and benchmarks.
__precompile__(false)

using ADTypes: ADTypes, AutoForwardDiff, AutoReverseDiff, AutoMooncake,
    AutoMooncakeForward, AutoEnzyme
using DifferentiationInterface: DifferentiationInterface, Constant
import DifferentiationInterfaceTest as DIT
import ForwardDiff, ReverseDiff, Mooncake, Enzyme
using Distributions: Gamma, Exponential, cdf, cf, logpdf, mean, mgf, var
using ComposedDistributions: sequential, resolve, compete, parallel, choose
using SciMLBase: solve
using OrdinaryDiffEqTsit5: Tsit5
using LoweredDistributions
using LoweredDistributions: with_parameters, parameters  # public, not exported
using ComposedDistributions: reconstruct
using EpiAwareADTools: EpiAwareADTools
using CensoredDistributions: CensoredDistributions  # discretises the kernels
using ComposableRecurrences: delay_masses
using LoweredDistributions: initial_distribution, subgenerator
using LoweredDistributions: ctmc, transition_probability, absorption_probability
using LoweredDistributions: ode_problem

export scenarios, backends, broken_scenario_names,
    backend_broken_scenarios, backend_skip_scenarios

const CTMC_BUILDER = "ctmc(specs...) builder + transition_probability gradient"
const MATRIX_EXP_DIRECT = "matrix_exp/transition_probability direct gradient"
const PHASE_TYPE_H2 = "phase_type hyperexponential (α, S) gradient"
const ODE_SURVIVAL = "ode_problem solve survival gradient (PhaseType)"
const ODE_SURVIVAL_DIRECT =
    "ode_problem solve survival gradient (PhaseType, direct)"
const MATRIX_EXPONENTIAL_MGF = "MatrixExponential mgf gradient"
const MATRIX_EXPONENTIAL_CF = "MatrixExponential cf gradient (real part)"
const MATRIX_EXPONENTIAL_LOGPDF = "MatrixExponential logpdf gradient"
const MATRIX_EXPONENTIAL_CDF = "MatrixExponential cdf gradient"
const MATRIX_EXPONENTIAL_MEAN = "MatrixExponential mean gradient"
const MATRIX_EXPONENTIAL_KERNEL = "MatrixExponential renewal kernel gradient"
const COXIAN_PHASE_TYPE_DIST_CDF = "PhaseTypeDist of a Coxian cdf gradient"
const COXIAN_PHASE_TYPE_DIST_LOGPDF =
    "PhaseTypeDist of a Coxian logpdf gradient"
const COXIAN_PHASE_TYPE_DIST_MEAN = "PhaseTypeDist of a Coxian mean gradient"
const PIECEWISE_ME_CDF = "MatrixExponential (piecewise) cdf gradient"
const PIECEWISE_ME_LOGPDF = "MatrixExponential (piecewise) logpdf gradient"
const PIECEWISE_ME_MEAN = "MatrixExponential (piecewise) mean gradient"
const PIECEWISE_ME_VAR = "MatrixExponential (piecewise) variance gradient"
const PIECEWISE_ME_KERNEL =
    "MatrixExponential (piecewise) renewal kernel gradient"
const PHASE_TYPE_DIST_CDF = "PhaseTypeDist cdf gradient"
const PHASE_TYPE_DIST_CDF_SHORT =
    "PhaseTypeDist cdf gradient (short time series)"
const PIECEWISE_ABSORPTION = "PiecewiseCTMC absorption_probability gradient"
const PIECEWISE_ODE = "PiecewiseCTMC ode_problem solve gradient"
const PHASE_TYPE_DIST_ALPHA_CDF =
    "PhaseTypeDist cdf gradient (initial distribution fitted, short time)"
const PHASE_TYPE_DIST_ALPHA_CDF_LONG =
    "PhaseTypeDist cdf gradient (initial distribution fitted, long time)"
const PHASE_TYPE_DIST_ALPHA_LOGPDF =
    "PhaseTypeDist logpdf gradient (initial distribution fitted)"
const PHASE_TYPE_DIST_LOGPDF = "PhaseTypeDist logpdf gradient"
const ADAPTIVE_SURVIVAL = "lower(dist) adaptive-dispatch survival gradient"
const ADAPTIVE_ERLANG_INT =
    "lower(dist) adaptive Erlang survival gradient (integer shape)"
const ADAPTIVE_ERLANG_NONINT =
    "lower(dist) adaptive Erlang survival gradient (non-integer shape)"
const CANONICAL_ERLANG = "lower(dist, PhaseType) survival gradient (c² ≤ 1)"
const CANONICAL_H2 = "lower(dist, PhaseType) survival gradient (c² > 1)"
const FIXED_K_ERLANG =
    "lower(dist, PhaseType; phases) fixed-count survival gradient"
const COMPOSED_SCALAR = "lower(composer) scalar-composer survival gradient"
const COMPOSED_JOINT = "lower(composer) joint-CTMC transition gradient"
const WITH_PARAMETERS_ERLANG =
    "reconstruct(ErlangChain, rates) survival gradient"
const WITH_PARAMETERS_COXIAN =
    "reconstruct(Coxian, rates) survival gradient"
const WITH_PARAMETERS_PHASE_TYPE =
    "reconstruct(PhaseType, [α; vec(S)]) survival gradient"
const WITH_PARAMETERS_CTMC = "reconstruct(CTMC, rates) transition gradient"

# ForwardDiff reference gradient for a scenario function.
function _reference(f, θ, contexts)
    return DifferentiationInterface.gradient(
        f, AutoForwardDiff(), θ, contexts...
    )
end

# Rebuilds Q via `ctmc(specs...)` on every call, so the heterogeneous
# Pair-vararg spec parser is on the differentiated path.
function _ctmc_builder_nll(θ)
    m = ctmc(:well => (:ill => θ[1]), :ill => (:well => θ[2], :dead => θ[3]))
    return transition_probability(m, 5.0)[1, 2]
end

# The same kernel, with Q assembled directly (no `ctmc(specs...)` builder) so
# only `_matrix_exp`/`transition_probability` is exercised.
function _matrix_exp_direct(θ)
    Q = [
        -θ[1] θ[1] zero(θ[1])
        θ[2] -(θ[2] + θ[3]) θ[3]
        zero(θ[1]) zero(θ[1]) zero(θ[1])
    ]
    m = CTMC((:well, :ill, :dead), Q, nothing)
    return transition_probability(m, 5.0)[1, 2]
end

# The over-dispersed phase_type branch: pure smooth arithmetic, no rounding.
# `scv = 1 + exp(θ[1])` is > 1 for EVERY real θ (including θ = 0), so this is
# domain-total: Enzyme's and Mooncake's rule-preparation machinery evaluates a
# differentiated closure at points other than the scenario's declared `x`
# (observed here as a zero-vector probe — `phase_type(LogNormal(0.0, 0.0))`
# throws on its own finite-variance guard, which a domain-restricted scenario
# cannot survive regardless of how that guard is written). Routing straight
# to `_hyperexponential_fit` with an always-valid `scv` avoids that landmine
# while still exercising the exact fit arithmetic `phase_type` uses.
function _phase_type_h2(θ)
    scv = 1 + exp(θ[1])
    p = LoweredDistributions._hyperexponential_fit(2.0, scv)
    return sum(p.S)
end

# lower(Gamma(0.5, exp(θ[1]))) -> ode_problem -> a fixed-step Tsit5 solve ->
# the survival probability at t = 5. Shape 0.5 (over-dispersed, c² = 2
# regardless of scale) is a literal, so `lower` folds to a concrete `PhaseType`
# and the only remaining break is the ODE solve itself (isolated by
# `_ode_survival_direct` below). `exp(θ[1])` (not `θ[1]` directly) keeps the
# scale positive for EVERY real θ, including the θ = 0 rule-preparation probe
# Enzyme/Mooncake/ReverseDiff evaluate the closure at (a bare `θ[1]` scale hits
# `Gamma`'s `scale > 0` guard there, the same landmine
# `phase_type_hyperexponential` sidesteps above).
function _ode_survival(θ)
    chain = lower(Gamma(0.5, exp(θ[1])))
    prob = ode_problem(chain, (0.0, 5.0))
    sol = solve(
        prob, Tsit5(); dt = 0.01, adaptive = false, save_everystep = false
    )
    return sum(Array(sol)[1:2, end])
end

# Diagnostic twin of `_ode_survival`: the SAME fixed-step ODE solve, but
# building the PhaseType by hand rather than through `lower`. Confirms the
# `ode_problem`/Tsit5 differentiation break is the solve itself, not the
# lowering (both are a concrete `PhaseType` now — see the ODE_SURVIVAL note).
function _ode_survival_direct(θ)
    α = [0.6, 0.4]
    S = [-3.0 zero(θ[1]); zero(θ[1]) -exp(θ[1])]
    chain = LoweredDistributions.PhaseType(α, S)
    prob = ode_problem(chain, (0.0, 5.0))
    sol = solve(
        prob, Tsit5(); dt = 0.01, adaptive = false, save_everystep = false
    )
    return sum(Array(sol)[1:2, end])
end

# cdf and logpdf of the distribution a phase-type lowers to, through the
# `_matrix_expm1` and `_matrix_exp_scaled` paths.
function _phase_type_dist(θ)
    S = [-exp(θ[1]) exp(θ[1]); zero(θ[1]) -exp(θ[2])]
    return LoweredDistributions.PhaseTypeDist(
        LoweredDistributions.PhaseType([1.0, 0.0], S), 1.0
    )
end
_phase_type_dist_cdf(θ) = cdf(_phase_type_dist(θ), 1.7)
_phase_type_dist_cdf_short(θ) = cdf(_phase_type_dist(θ), 0.1)
_phase_type_dist_logpdf(θ) = logpdf(_phase_type_dist(θ), 1.7)

# The probability of absorption by a fixed time in a chain whose rate changes at
# t = 1, through the product of the per-interval matrix exponentials.
function _piecewise_absorption(θ)
    Q = [-exp(θ[1]) exp(θ[1]); zero(θ[1]) zero(θ[1])]
    m = PiecewiseCTMC(CTMC((:on, :done), Q, nothing), [1.0], [1.0, exp(θ[2])])
    return absorption_probability(m, :done, 2.5)
end

# The same quantity through an actual ODE solve, which differentiates the rate
# and the multiplier through the piecewise problem's own solve adjoint.
function _piecewise_ode_absorption(θ)
    Q = [-exp(θ[1]) exp(θ[1]); zero(θ[1]) zero(θ[1])]
    m = PiecewiseCTMC(CTMC((:on, :done), Q, nothing), [1.0], [1.0, exp(θ[2])])
    prob = ode_problem(m, (0.0, 2.5))
    sol = solve(
        prob, Tsit5(); dt = 0.01, adaptive = false, save_everystep = false
    )
    return Array(sol)[2, end]
end

# The same law with the initial distribution as a fitted parameter too. `α` and
# `S` are built as arrays of the tracked element type, which is what a fit
# through `with_parameters` produces: under ReverseDiff both are arrays of
# tracked scalars, and `-S * ones` comes back as one tracked array. The exit
# rates differ between the two phases, so the law does depend on `α`.
function _phase_type_dist_alpha(θ)
    T = eltype(θ)
    p = inv(1 + exp(-θ[1]))
    a, b = exp(θ[2]), exp(θ[3])
    S = T[-a 0.5 * b; 0.25 * a -0.5 * b]
    return LoweredDistributions.PhaseTypeDist(
        LoweredDistributions.PhaseType(T[p, 1 - p], S), 1.0
    )
end
_phase_type_dist_alpha_cdf(θ) = cdf(_phase_type_dist_alpha(θ), 0.1)
_phase_type_dist_alpha_cdf_long(θ) = cdf(_phase_type_dist_alpha(θ), 1.7)
_phase_type_dist_alpha_logpdf(θ) = logpdf(_phase_type_dist_alpha(θ), 1.7)

# A matrix-exponential law with a general exit vector, fitted in the two stage
# rates and the first stage's infectiousness.
function _matrix_exponential(θ)
    T = eltype(θ)
    a, b = exp(θ[1]), exp(θ[2])
    S = T[-a a; zero(T) -b]
    return LoweredDistributions.MatrixExponential(
        T[0.6, 0.4], S, T[exp(θ[3]), one(T)]
    )
end
_matrix_exponential_mgf(θ) = mgf(_matrix_exponential(θ), 0.4)
_matrix_exponential_cf(θ) = real(cf(_matrix_exponential(θ), 0.8))

# The generation time of a Coxian lowering with a per-stage infectiousness,
# fitted in the two stage rates and the first stage's infectiousness. The
# initial distribution and the sub-generator are read off the lowering, so the
# sub-generator is built element by element.
function _coxian_matrix_exponential(θ)
    c = LoweredDistributions.Coxian(exp.(θ[1:2]), [1.0, 1.0])
    return LoweredDistributions.MatrixExponential(
        initial_distribution(c), subgenerator(c), [0.3, exp(θ[3])]
    )
end
_matrix_exponential_logpdf(θ) = logpdf(_coxian_matrix_exponential(θ), 6.0)
_matrix_exponential_cdf(θ) = cdf(_coxian_matrix_exponential(θ), 1.7)
_matrix_exponential_mean(θ) = mean(_coxian_matrix_exponential(θ))
function _matrix_exponential_kernel(θ)
    return sum(abs2, delay_masses(_coxian_matrix_exponential(θ), 8))
end

# The phase-type law of a Coxian lowering, read off element by element as
# `lowering_to_distribution` consumers do, so the sub-generator is built from
# scalars of mixed origin under ReverseDiff.
function _coxian_phase_type_dist(θ)
    c = LoweredDistributions.Coxian(exp.(θ[1:2]), [1.0, 1.0])
    pt = LoweredDistributions.PhaseType(
        initial_distribution(c), subgenerator(c)
    )
    return LoweredDistributions.PhaseTypeDist(pt, 1.0)
end
_coxian_phase_type_dist_cdf(θ) = cdf(_coxian_phase_type_dist(θ), 1.7)
_coxian_phase_type_dist_logpdf(θ) = logpdf(_coxian_phase_type_dist(θ), 1.7)
_coxian_phase_type_dist_mean(θ) = mean(_coxian_phase_type_dist(θ))

# A two-stage chain whose speed changes at one break, weighted by a per-stage
# infectiousness: the matrix-exponential law of a piecewise chain, fitted in the
# two stage rates and the later multiplier. A time past the break makes the
# cdf and density cross it.
function _piecewise_matrix_exponential(θ)
    chain = LoweredDistributions.ctmc(
        :a => (:b => exp(θ[1])), :b => (:done => exp(θ[2]))
    )
    pw = LoweredDistributions.PiecewiseCTMC(chain, [1.0], [1.0, exp(θ[3])])
    return LoweredDistributions.MatrixExponential(
        initial_distribution(pw), pw, [0.3, 1.0]
    )
end
_piecewise_me_cdf(θ) = cdf(_piecewise_matrix_exponential(θ), 1.7)
_piecewise_me_logpdf(θ) = logpdf(_piecewise_matrix_exponential(θ), 2.3)
_piecewise_me_mean(θ) = mean(_piecewise_matrix_exponential(θ))
_piecewise_me_kernel(θ) = sum(abs2, delay_masses(_piecewise_matrix_exponential(θ), 8))
_piecewise_me_var(θ) = var(_piecewise_matrix_exponential(θ))

# The phase-type survival P(T > t) = sum(α' exp(S t)), read straight off a
# canonical (α, S) with the package's own matrix exponential. No ODE solver is
# involved, so these scenarios isolate the lowering's differentiability from
# the separate "AD through an OrdinaryDiffEq solve" limitation the two
# ode_survival scenarios above carry.
function _pt_survival(pt, t)
    return sum(transpose(pt.α) * EpiAwareADTools.matrix_exp(pt.S .* t))
end

# The adaptive dispatch on the over-dispersed (c² > 1) branch, via one-argument
# `lower(d)`. Shape 0.5 is a literal, so `lower`'s hyperexponential arm folds to
# a concrete `PhaseType` (it builds the fit directly, not through `phase_type`'s
# own `Union` return), and the survival differentiates on every backend — this
# was the Enzyme break (`IllegalTypeAnalysisException` on the leaked
# `Union`) before that arm was made concrete.
function _adaptive_survival(θ)
    pt = PhaseType(lower(Gamma(0.5, exp(θ[1]))))
    return _pt_survival(pt, 5.0)
end

# The adaptive dispatch on the Erlang (c² ≤ 1) branch, via one-argument
# `lower(d)`, for an integer shape: `lower(Gamma(3.0, ·))` folds to a concrete
# `ErlangChain` whose per-stage rate carries the AD element type, so the
# survival differentiates on every backend, Enzyme forward and reverse
# included. Shape 3.0 is a literal, so the structural branch is decided at
# compile time (the fitting invariant: phase count is fixed, only the rate is
# inferred) and no `Union` reaches the differentiated code.
function _adaptive_erlang_int(θ)
    return _pt_survival(PhaseType(lower(Gamma(3.0, exp(θ[1])))), 5.0)
end

# The same adaptive Erlang path for a non-integer shape still under-dispersed
# (c² = 1 / 2.5 = 0.4 ≤ 1), so `lower` moment-matches to an Erlang chain rather
# than reading an exact leaf. Covers the "non-integer shape" half of the
# acceptance: the moment-matched rate is a smooth function of the scale and
# carries the dual identically.
function _adaptive_erlang_noninteger(θ)
    return _pt_survival(PhaseType(lower(Gamma(2.5, exp(θ[1])))), 5.0)
end

# The type-stable twin: `lower(dist, PhaseType)` always returns the same
# concrete type whatever the value, so it differentiates on every backend
# without depending on a literal shape folding the branch (the way the
# `adaptive_*` scenarios do). Shape 3 (c² = 1/3 ≤ 1) takes the Erlang branch;
# the canonical form builds (α, S) directly.
function _canonical_erlang_survival(θ)
    return _pt_survival(lower(Gamma(3.0, exp(θ[1])), PhaseType), 5.0)
end

# The same canonical entry point on the over-dispersed (c² = 2 > 1) branch,
# so both sides of the fit's runtime branch are covered.
function _canonical_h2_survival(θ)
    return _pt_survival(lower(Gamma(0.5, exp(θ[1])), PhaseType), 5.0)
end

# The fixed-phase-count entry point `lower(dist, PhaseType; phases = k)`: a
# k-stage Erlang whose rate matches `mean(dist)`, so the (α, S) dimension is
# constant as θ varies. Here θ moves the Gamma SHAPE, which the adaptive
# `round(1 / c²)` count would step discontinuously (undifferentiable at the
# rounding boundaries); fixing `phases = 5` pins the structure so only the
# continuous rate carries the AD dual, and the survival gradient is then clean
# on every backend, Enzyme included. This is the AD-stable fitting path.
function _fixed_k_survival(θ)
    return _pt_survival(
        lower(Gamma(exp(θ[1]), 1.0), PhaseType; phases = 5), 5.0
    )
end

# The composer methods of `lower` (the ComposedDistributions extension), which
# had no AD coverage at all until the cast was removed: every one of them
# canonicalised each component to a concrete `Matrix{Float64}` and assembled
# into untyped `zeros`, so a differentiated component rate hit
# `MethodError: Float64(::Dual)`. Two scenarios cover the two lowering shapes.
#
# The scalar composers, which fold into one phase-type. `sequential` of a
# `resolve` and a `compete` puts all three scalar assemblers on the
# differentiated path in one gradient (the series block, the hyper-phase-type
# mixture and its block-diagonal, and the competing-risks Kronecker sum), on
# top of the canonicalisation they share. The structure is fixed and only the
# rates move, so as with the `adaptive_*` scenarios no phase count depends on
# θ; `exp(θ[1])` keeps every scale positive at the θ = 0 probe the
# Enzyme/Mooncake/ReverseDiff rule preparation evaluates the closure at.
function _composed_scalar_survival(θ)
    d = sequential(
        resolve(
            :a => (Exponential(exp(θ[1])), 0.3),
            :b => (Exponential(5.0), 0.7)
        ),
        compete(:c => Exponential(2.0), :d => Exponential(exp(θ[1])))
    )
    return _pt_survival(lower(d), 5.0)
end

# The vector composers, which lower to a joint CTMC rather than a phase-type,
# read through the package's own matrix exponential. `parallel` covers the
# Kronecker-sum generator over the product state space (`[1, end]` is the
# probability both branches have absorbed by t = 5) and `choose` covers the
# block-diagonal union (`[1, 2]` is the first alternative's own absorption, the
# only θ-dependent entry — the block-diagonal row sums are constant).
function _composed_joint_transition(θ)
    p = lower(parallel(:a => Exponential(exp(θ[1])), :b => Exponential(3.0)))
    c = lower(choose(:a => Exponential(exp(θ[1])), :b => Exponential(3.0)))
    return transition_probability(p, 5.0)[1, end] +
        transition_probability(c, 5.0)[1, 2]
end

# The `with_parameters` verb: a fitting loop lowers once to fix the structure,
# then rebuilds only the continuous parameters under the sampler. Every
# scenario above differentiates `lower` itself, so none of them would catch a
# break here. Each closure builds its structure from literals, so only the
# rates carry the dual.

# `ErlangChain`: per-stage rates.
function _with_parameters_erlang_survival(θ)
    e = lower(Gamma(3.0, 1.0))
    return _pt_survival(PhaseType(reconstruct(e, [exp(θ[1])])), 5.0)
end

# `Coxian`: per-phase rates, continue/absorb probabilities structural.
function _with_parameters_coxian_survival(θ)
    c = Coxian([1.0, 2.0], [0.4, 0.0])
    return _pt_survival(
        PhaseType(reconstruct(c, [exp(θ[1]), exp(θ[2])])), 5.0
    )
end

# `PhaseType`: raw `[α; vec(S)]`. `with_parameters` reshapes S column-major, so
# the entries run down each column to build the chain `[-r1 r1; 0 -r2]`; a
# row-major vector would leave phase 2 unreachable and r2's gradient zero.
function _with_parameters_phase_type_survival(θ)
    p = PhaseType([1.0, 0.0], [-2.0 2.0; 0.0 -3.0])
    r1, r2 = exp(θ[1]), exp(θ[2])
    return _pt_survival(
        reconstruct(p, [1.0, 0.0, -r1, zero(r1), r1, -r2]), 5.0
    )
end

# `CTMC`: existing off-diagonals, row-major. `with_parameters` rebuilds Q
# directly, so unlike `_ctmc_builder_nll` this is clean on Enzyme — hence the
# direct `CTMC(states, Q)` constructor here, since `ctmc(specs...)` would put
# the very construct this bypasses back on the differentiated path.
function _with_parameters_ctmc_transition(θ)
    Q = [
        -0.5 0.5 0.0
        0.2 -0.3 0.1
        0.0 0.0 0.0
    ]
    m = CTMC((:well, :ill, :dead), Q, nothing)
    return transition_probability(
        reconstruct(m, [exp(θ[1]), exp(θ[2]), exp(θ[3])]), 5.0
    )[1, 2]
end

@doc raw"""
    scenarios(; with_reference = false, category = :marginal)

The AD gradient scenarios. Each is a `DIT.Scenario{:gradient, :out}` whose
`res1` carries a ForwardDiff reference when `with_reference = true`. Only the
`:marginal` category exists (this package has no latent/marginal split).
"""
function scenarios(; with_reference::Bool = false, category::Symbol = :marginal)
    out = DIT.Scenario{:gradient, :out}[]

    θ1 = [0.2, 0.3, 0.1]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _ctmc_builder_nll, θ1;
            name = CTMC_BUILDER,
            res1 = if with_reference
                _reference(_ctmc_builder_nll, θ1, ())
            end
        )
    )

    θ2 = [0.2, 0.3, 0.1]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _matrix_exp_direct, θ2;
            name = MATRIX_EXP_DIRECT,
            res1 = if with_reference
                _reference(_matrix_exp_direct, θ2, ())
            end
        )
    )

    θ3 = [0.5]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _phase_type_h2, θ3;
            name = PHASE_TYPE_H2,
            res1 = with_reference ? _reference(_phase_type_h2, θ3, ()) : nothing
        )
    )

    θ4 = [log(1.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _ode_survival, θ4;
            name = ODE_SURVIVAL,
            res1 = with_reference ? _reference(_ode_survival, θ4, ()) : nothing
        )
    )

    θ7 = [0.3, 0.1, 0.1]
    for (nm, fn) in (
            (PHASE_TYPE_DIST_ALPHA_CDF, _phase_type_dist_alpha_cdf),
            (PHASE_TYPE_DIST_ALPHA_CDF_LONG, _phase_type_dist_alpha_cdf_long),
            (PHASE_TYPE_DIST_ALPHA_LOGPDF, _phase_type_dist_alpha_logpdf),
        )
        push!(
            out,
            DIT.Scenario{:gradient, :out}(
                fn, θ7; name = nm,
                res1 = with_reference ? _reference(fn, θ7, ()) : nothing
            )
        )
    end

    θ3 = [log(1.2), log(0.7), 0.1]
    for (nm, fn) in (
            (MATRIX_EXPONENTIAL_MGF, _matrix_exponential_mgf),
            (MATRIX_EXPONENTIAL_CF, _matrix_exponential_cf),
        )
        push!(
            out,
            DIT.Scenario{:gradient, :out}(
                fn, θ3; name = nm,
                res1 = with_reference ? _reference(fn, θ3, ()) : nothing
            )
        )
    end

    θ3 = [log(0.2), log(0.25), log(0.5)]
    for (nm, fn) in (
            (MATRIX_EXPONENTIAL_LOGPDF, _matrix_exponential_logpdf),
            (MATRIX_EXPONENTIAL_CDF, _matrix_exponential_cdf),
            (MATRIX_EXPONENTIAL_MEAN, _matrix_exponential_mean),
            (MATRIX_EXPONENTIAL_KERNEL, _matrix_exponential_kernel),
        )
        push!(
            out,
            DIT.Scenario{:gradient, :out}(
                fn, θ3; name = nm,
                res1 = with_reference ? _reference(fn, θ3, ()) : nothing
            )
        )
    end

    θ2 = [log(0.2), log(0.25)]
    for (nm, fn) in (
            (COXIAN_PHASE_TYPE_DIST_CDF, _coxian_phase_type_dist_cdf),
            (COXIAN_PHASE_TYPE_DIST_LOGPDF, _coxian_phase_type_dist_logpdf),
            (COXIAN_PHASE_TYPE_DIST_MEAN, _coxian_phase_type_dist_mean),
        )
        push!(
            out,
            DIT.Scenario{:gradient, :out}(
                fn, θ2; name = nm,
                res1 = with_reference ? _reference(fn, θ2, ()) : nothing
            )
        )
    end

    θp = [log(2.0), log(1.5), log(2.0)]
    for (nm, fn) in (
            (PIECEWISE_ME_CDF, _piecewise_me_cdf),
            (PIECEWISE_ME_LOGPDF, _piecewise_me_logpdf),
            (PIECEWISE_ME_MEAN, _piecewise_me_mean),
            (PIECEWISE_ME_KERNEL, _piecewise_me_kernel),
            (PIECEWISE_ME_VAR, _piecewise_me_var),
        )
        push!(
            out,
            DIT.Scenario{:gradient, :out}(
                fn, θp; name = nm,
                res1 = with_reference ? _reference(fn, θp, ()) : nothing
            )
        )
    end

    θ6 = [log(1.2), log(0.7)]
    for (nm, fn) in (
            (PHASE_TYPE_DIST_CDF, _phase_type_dist_cdf),
            (PIECEWISE_ABSORPTION, _piecewise_absorption),
            (PIECEWISE_ODE, _piecewise_ode_absorption),
            (PHASE_TYPE_DIST_CDF_SHORT, _phase_type_dist_cdf_short),
            (PHASE_TYPE_DIST_LOGPDF, _phase_type_dist_logpdf),
        )
        push!(
            out,
            DIT.Scenario{:gradient, :out}(
                fn, θ6; name = nm,
                res1 = with_reference ? _reference(fn, θ6, ()) : nothing
            )
        )
    end

    θ5 = [log(1.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _ode_survival_direct, θ5;
            name = ODE_SURVIVAL_DIRECT,
            res1 = with_reference ? _reference(_ode_survival_direct, θ5, ()) :
                nothing
        )
    )

    θ6 = [log(1.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _adaptive_survival, θ6;
            name = ADAPTIVE_SURVIVAL,
            res1 = with_reference ? _reference(_adaptive_survival, θ6, ()) :
                nothing
        )
    )

    θ6e = [log(1.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _adaptive_erlang_int, θ6e;
            name = ADAPTIVE_ERLANG_INT,
            res1 = with_reference ? _reference(_adaptive_erlang_int, θ6e, ()) :
                nothing
        )
    )

    θ6n = [log(1.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _adaptive_erlang_noninteger, θ6n;
            name = ADAPTIVE_ERLANG_NONINT,
            res1 = with_reference ?
                _reference(_adaptive_erlang_noninteger, θ6n, ()) : nothing
        )
    )

    θ7 = [log(1.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _canonical_erlang_survival, θ7;
            name = CANONICAL_ERLANG,
            res1 = with_reference ?
                _reference(_canonical_erlang_survival, θ7, ()) : nothing
        )
    )

    θ8 = [log(1.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _canonical_h2_survival, θ8;
            name = CANONICAL_H2,
            res1 = with_reference ?
                _reference(_canonical_h2_survival, θ8, ()) : nothing
        )
    )

    θ9 = [log(3.0)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _fixed_k_survival, θ9;
            name = FIXED_K_ERLANG,
            res1 = with_reference ?
                _reference(_fixed_k_survival, θ9, ()) : nothing
        )
    )

    θ10 = [log(2.0)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _composed_scalar_survival, θ10;
            name = COMPOSED_SCALAR,
            res1 = with_reference ?
                _reference(_composed_scalar_survival, θ10, ()) : nothing
        )
    )

    θ11 = [log(2.0)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _composed_joint_transition, θ11;
            name = COMPOSED_JOINT,
            res1 = with_reference ?
                _reference(_composed_joint_transition, θ11, ()) : nothing
        )
    )

    θ12 = [log(2.0)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _with_parameters_erlang_survival, θ12;
            name = WITH_PARAMETERS_ERLANG,
            res1 = with_reference ?
                _reference(_with_parameters_erlang_survival, θ12, ()) : nothing
        )
    )

    θ13 = [log(1.5), log(2.5)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _with_parameters_coxian_survival, θ13;
            name = WITH_PARAMETERS_COXIAN,
            res1 = with_reference ?
                _reference(_with_parameters_coxian_survival, θ13, ()) : nothing
        )
    )

    θ14 = [log(2.0), log(3.0)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _with_parameters_phase_type_survival, θ14;
            name = WITH_PARAMETERS_PHASE_TYPE,
            res1 = with_reference ?
                _reference(
                    _with_parameters_phase_type_survival, θ14, ()
                ) : nothing
        )
    )

    θ15 = [log(0.5), log(0.2), log(0.1)]
    push!(
        out,
        DIT.Scenario{:gradient, :out}(
            _with_parameters_ctmc_transition, θ15;
            name = WITH_PARAMETERS_CTMC,
            res1 = with_reference ?
                _reference(_with_parameters_ctmc_transition, θ15, ()) : nothing
        )
    )

    return out
end

@doc raw"""
    backends()

The AD backends to test, as `(; name, backend)` named tuples.
"""
function backends()
    return [
        (name = "ForwardDiff", backend = AutoForwardDiff()),
        (
            name = "ReverseDiff (tape)",
            backend = AutoReverseDiff(compile = false),
        ),
        (
            name = "ReverseDiff (compiled)",
            backend = AutoReverseDiff(compile = true),
        ),
        (
            name = "Mooncake reverse",
            backend = AutoMooncake(config = nothing),
        ),
        (name = "Mooncake forward", backend = AutoMooncakeForward()),
        (
            name = "Enzyme reverse",
            backend = AutoEnzyme(mode = Enzyme.Reverse),
        ),
        (
            name = "Enzyme forward",
            backend = AutoEnzyme(mode = Enzyme.Forward),
        ),
    ]
end

"Scenario names broken on every backend."
broken_scenario_names() = String[]

@doc raw"""
    backend_broken_scenarios()

Per-backend broken scenario names. Empty for every backend: every scenario
differentiates correctly on all seven.
"""
function backend_broken_scenarios()
    return Dict{String, Set{String}}(
        "ForwardDiff" => Set{String}(),
        "ReverseDiff (tape)" => Set{String}(),
        "ReverseDiff (compiled)" => Set{String}(),
        "Mooncake reverse" => Set{String}(),
        "Mooncake forward" => Set{String}(),
        "Enzyme reverse" => Set{String}(),
        "Enzyme forward" => Set{String}()
    )
end

@doc raw"""
    backend_skip_scenarios()

Per-backend scenario names too unstable to run at all. Empty.
"""
function backend_skip_scenarios()
    return Dict{String, Set{String}}()
end

end # module ADFixtures
