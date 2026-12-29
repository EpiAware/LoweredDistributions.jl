# PACKAGE-OWNED — scaffold writes this once and never overwrites it.
#
# Package-specific configuration read by the managed `make.jl`. It drives the
# Literate.jl tutorial pipeline and the README/index link rewrites, and lists
# the linkcheck URLs to ignore. The defaults below build a site with no
# tutorials, so a fresh package needs no edits here; fill these in as the docs
# grow. CensoredDistributions.jl's `docs/make.jl` is a worked example of the
# values these consts take.

# Tutorial source `.jl` files (Literate scripts) under `TUTORIALS_SUBDIR`.
#
# Light tutorials emit `@example` blocks that Documenter runs in-process; keep
# cheap tutorials here.
#
# `lowering-backends.jl` is the lowering overview and `fitting-ad-stable.jl` the
# AD-stable-fitting page: neither loads a heavy simulation backend (Catalyst /
# SciMLBase / JumpProcesses / AlgebraicPetri), so both run in-process. `lowering-backends.jl` also loads CairoMakie +
# AlgebraOfGraphics + DataFramesMeta for its faithfulness plots — plotting deps alone do not make
# a tutorial heavy, matching ModifiedDistributions.jl's `composed-chains.jl`
# precedent. The per-backend pages that load a heavy backend are
# `HEAVY_TUTORIALS` below.
const LIGHT_TUTORIALS = [
    "lowering-forms.jl", "lowering-backends.jl",
    "fitting-ad-stable.jl",
]

# `ad-comparison.jl` under `docs/src/benchmarks/` renders the AD backend cost
# comparison (and carries the `@id ad-backends` anchor).
const HEAVY_BENCHMARKS = ["ad-comparison.jl"]
const BENCHMARK_STUBS = [
    "ad-comparison.md" => "# [AD backend comparison](@id ad-comparison)\n\n## [Choosing a backend](@id ad-backends)",
]

# Heavy tutorials (live MCMC fits, multi-backend AD, plotting) are each
# executed once in a fresh subprocess so native/memory state cannot accumulate.
#
# One page per backend, each loading its own backend package: SciMLBase +
# OrdinaryDiffEqTsit5, Catalyst, JumpProcesses, and AlgebraicPetri (which shells
# out to the isolated `test/algebraic_petri` environment). Because each runs in
# its own subprocess, the Catalyst page and the AlgebraicPetri page never share
# an environment.
const HEAVY_TUTORIALS = [
    "backend-sciml.jl",
    "backend-catalyst.jl",
    "backend-jump.jl",
    "backend-petri.jl",
    "composing-delays.jl",
    "outbreak-model.jl",
]

# Where the tutorial `.jl` sources and rendered `.md` pages live, relative to
# `docs/src`.
const TUTORIALS_SUBDIR = "tutorials"

# Managed `docs/pages.jl` Diátaxis navigation entries.
const TUTORIALS = [
    "Lowering" => [
        "The forms a lowering can take" => "lowering-forms.md",
        "Lowering a distribution to a dynamical system" => "lowering-backends.md",
        "SciMLBase: the ODE view" => "backend-sciml.md",
        "Catalyst: reaction networks" => "backend-catalyst.md",
        "JumpProcesses: stochastic simulation" => "backend-jump.md",
        "AlgebraicPetri: Petri nets" => "backend-petri.md",
        "Composing delays" => "composing-delays.md",
        "An outbreak model from a tree of delays" => "outbreak-model.md",
    ],
    "Fitting a lowering with gradients" => "fitting-ad-stable.md",
]

const DEVELOPMENT_EXTEND_PAGE = "Extending LoweredDistributions" => "developer/extending.md"

# Fast-build stubs (`--skip-notebooks`): `"file.md" => "# Heading"` pairs. The
# heading should preserve the tutorial's `@id` (e.g.
# `"# [Title](@id my-anchor)"`) so cross-references from other pages still
# resolve in a fast build. Only the heavy per-backend pages are stubbed; the
# light overview always renders (and carries the `lowering-backends` anchor).
const TUTORIAL_STUBS = [
    "backend-sciml.md" => "# [SciMLBase: the ODE view](@id backend-sciml)",
    "backend-catalyst.md" => "# [Catalyst: the reaction-network view](@id backend-catalyst)",
    "backend-jump.md" => "# [JumpProcesses: the exact stochastic view](@id backend-jump)",
    "backend-petri.md" => "# [AlgebraicPetri: the Petri-net view](@id backend-petri)",
    "composing-delays.md" => "# [Composing delays](@id composing-delays)",
    "outbreak-model.md" => "# [An outbreak model from a tree of delays](@id outbreak-model)",
]

# Heavy tutorials that always render from their `TUTORIAL_STUBS` heading and
# never execute, independent of `--skip-notebooks` — the escape hatch for a
# heavy tutorial with a problem of its own (e.g. a model that does not
# terminate in reasonable time), so it need not block its siblings from
# running for real. Leave empty; every heavy tutorial with no such problem
# should execute.
const FORCE_STUB_TUTORIALS = String[]

# Regexes for URLs to skip during the (full-build) linkcheck, e.g. a page
# published by a separate workflow that is not yet live.
#
# - the stable docs URL: published by the Documenter deploy workflow, which
#   has not run yet for this brand-new package (no `gh-pages`/`stable` tag),
#   so it 404s until the first real deploy.
# - the GitHub Discussions URL: the managed README's standard "ask a
#   question" link; Discussions is not yet enabled on this repository.
const LINKCHECK_IGNORE = [
    r"^https://lowereddistributions\.epiaware\.org/stable/?$",
    r"^https://github\.com/EpiAware/LoweredDistributions\.jl/discussions/?$",
]

# README -> index.md link rewrites: `from => to` pairs applied line by line,
# e.g. rewriting an absolute docs URL to an in-site `@ref` so links stay within
# the built version.
#
# The README's tutorial link points at the published site; on the generated
# home page it should stay inside the built version, so it is rewritten to the
# tutorial's own `@ref` anchor.
#
# The `CITATION.cff` rewrite this list used to carry is gone. It worked around
# the managed README emitting a repo-relative link that the docs site cannot
# resolve; the kit now emits the absolute GitHub blob URL itself, so the pair
# would never match and the workaround is dead.
const INDEX_REWRITES = [
    "(https://lowereddistributions.epiaware.org/dev/tutorials/lowering-backends)" => "(@ref lowering-backends)",
    "(https://lowereddistributions.epiaware.org/dev/tutorials/)" => "(@ref getting-started)",
]

# Whether README ```julia blocks become runnable `@example readme` blocks on the
# generated home page. Keep `true` when the README's examples are real, runnable
# code; set `false` when they are illustrative (placeholder names) and must not
# execute.
const README_EXECUTE = true

# README headings whose whole section (heading + body, up to the next heading
# of the same or a higher level) is dropped when generating the home page. The
# managed badge block is always stripped via its `<!-- badges:start/end -->`
# markers; this list is the package-owned hook for omitting any OTHER named
# section from the home page (the managed build hardcodes none). Leave empty to
# keep the whole README — content tables and all.
const INDEX_STRIP_SECTIONS = String[]

# Whether the build generates the benchmark page (`src/benchmarks.md`): the
# package-owned `docs/benchmarks.md` prose hook plus the rendered performance
# history (the timeline published to the repo's `benchmarks` branch). Defaults
# to the `benchmarks` flag the package was scaffolded with; `false` drops the
# page and `make.jl` also omits its `pages.jl` nav entry.
const BENCHMARK_PAGE = true

# AlgebraicPetri 0.10 caps Catalyst at 13, so it cannot share the docs
# environment with Catalyst 16 and 17.
# The AlgebraicPetri demo runs in the isolated `test/algebraic_petri`
# environment instead (see the AlgebraicPetri tutorial).
const EXTENSION_TRIGGERS_NOT_IN_DOCS = ["AlgebraicPetri"]
