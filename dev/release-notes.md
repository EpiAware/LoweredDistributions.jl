# Release notes

Every release of this package is published as a GitHub release. The most recent are reproduced below, as they were written there.

## v0.1.0

Released 2026-08-09. [Read it on GitHub](https://github.com/EpiAware/LoweredDistributions.jl/releases/tag/v0.1.0).

First release of tools for lowering distributions.

**Merged pull requests:**
- feat: wave-1 concrete lowerings — CTMC, ErlangChain/Coxian/PhaseType, phase_type fit, Catalyst ext (#13) (@seabbs-bot)

- feat: wave-2 SciMLBase ODE extension — ode_problem, generic linear-generator ODE (#15) (@seabbs-bot)

- feat: wave-2 AlgebraicPetri extension — petri_net, LabelledPetriNet from any lowering (#17) (@seabbs-bot)

- feat: wave-2 JumpProcesses extension — jump_problem, exact CTMC path simulation (#18) (@seabbs-bot)

- fix: restore missing docs page + fix Documenter build failures on main (#19) (@seabbs-bot)

- docs: real getting-started tutorial demonstrating all four backends (#20) (#27) (@seabbs-bot)

- feat: type-stable lower(dist, PhaseType) for AD-safe lowering (#16) (#28) (@seabbs-bot)

- ci: run the isolated AlgebraicPetri extension tests in CI (#21) (#29) (@seabbs-bot)

- chore: adopt the 1.11 Julia floor (drop lts from the test matrix) (#31) (@seabbs-bot)

- chore: re-sync managed infrastructure with the current kit template (#33) (@seabbs-bot)

- fix(docs): set deploy_url to the subdomain so the deployed CSS resolves (#37) (@seabbs-bot)

- fix: https:// scheme in docs deploy_url (CSS 404 hotfix) (#39) (@seabbs-bot)

- docs: drop the kit-tooling pages from the LD site (#41) (#44) (@seabbs-bot)

- docs: one page per backend (#40) (#45) (@seabbs-bot)

- feat: fixed-count lowering for AD-stable fitting (#42/#43, part 1) (#46) (@seabbs-bot)

- feat: lower(::Convolved) lowering bridge (#25) (#47) (@seabbs-bot)

- docs: fitting a lowered distribution under AD, stably (#42/#43 part 2) (#48) (@seabbs-bot)

- docs: composing delays via convolution tutorial (#25 demo) (#49) (@seabbs-bot)

- docs: wire the orphaned AD tutorial and tighten the guide pages (#53) (@seabbs-bot)

- refactor: move AbstractLowering/AbstractChainTrick to public-not-exported (#56) (@seabbs-bot)

- docs: reveal the sub-generator matrix in the README quickstart (#57) (@seabbs-bot)

- docs: add a minimal developer page (adding a lowering or a backend) (#58) (@seabbs-bot)

- feat: host the ComposedDistributions lowering extension (lockstep pair 1/2) (#59) (@seabbs-bot)

- feat: host the ModifiedDistributions lowering extension (lockstep pair 2/2) (#60) (@seabbs-bot)

- test: repin ComposedDistributions and ModifiedDistributions to main (#61) (@seabbs-bot)

- ci(deps): bump EpiAware/.github/.github/workflows/docs-preview-cleanup.yml from dc919e0d1674c16d1518df07eda5ee0be09b47e2 to 6fcdcde033ec670ac3832b239427fd2ded591bbc (#64) (@dependabot[bot])

- chore(deps): update DifferentiationInterfaceTest requirement from 0.9, 0.10 to 0.9, 0.10, 0.11 (#65) (@dependabot[bot])

- chore(deps): update JET requirement from 0.9, 0.10 to 0.9, 0.10, 0.11 (#66) (@dependabot[bot])

- ci: qualify the scaffold_update call ahead of the kit's export-to-public move (#67) (@seabbs-bot)

- feat: enable KIT benchmarks (core + AD) and the benchmarks docs page (#76) (@seabbs-bot)

- fix: adaptive lower(d) is AD-stable on the Erlang path (#73) (#77) (@seabbs-bot)

- docs: plot every lowering tutorial + composed/modified round-trip (#68, #69) (#78) (@seabbs-bot)

- docs: replace the placeholder logo with a real one (#71) (#79) (@seabbs-bot)

- feat: add update/parameters for lowered objects (#75) (#80) (@seabbs-bot)

- docs: add a live framework-specialisation check to the benchmarks page (#81) (@seabbs-bot)

- fix: pin back to registered ConvolvedDistributions 0.2.0, widen compat (#82) (@seabbs-bot)

- ci: group Dependabot updates and repair template sync (#95) (@seabbs-bot)

- ci(deps): bump the github-actions group with 12 updates (#96) (@dependabot[bot])

- fix: thread element type through the composed lowering so composers differentiate (#98) (@seabbs-bot)

- fix: widen ConvolvedDistributions compat to admit 0.3 (#100) (@seabbs-bot)

- ci(deps): bump the github-actions group with 9 updates (#102) (@dependabot[bot])

- chore(deps): update JET requirement from 0.9, 0.10, 0.11 to 0.9, 0.10, 0.11, 0.12 in the julia group across 1 directory (#103) (@dependabot[bot])

- feat!: drop the ModifiedDistributions lowering bridge so 0.1.0 can register (#104) (@seabbs-bot)

- chore: admit ComposedDistributions 0.2 (#108) (@seabbs-bot)

**Closed issues:**
- Port in package structure from censoreddistributions (#1)

- Define scope in getting started and overview (#2)

- lower(dist) returns a Union (ErlangChain|PhaseType) that breaks AD on all but ForwardDiff (#16)

- docs: add a real getting-started tutorial (quickstart is still a placeholder) (#20)

- AlgebraicPetri ext tests live in an isolated env — verify template-sync doesn't silently break it (#21)

- Host the ComposedDistributions lowering extension: lower(::composer) → spec (#22)

- Host the ModifiedDistributions lowering extension: lower(::modified) → spec (PARTIAL) (#23)

- Host the ConvolvedDistributions lowering extension: lower(::Convolved) → phase-type chain (#25)

- CI: coverage job is red on main — repo has no CODECOV_TOKEN (#30)

- infra: main has drifted from the current EpiAwarePackageTools template (9 managed files + 1 missing workflow) (#32)

- docs: render the managed AD-backends page (needs ~9 docs deps) (#34)

- docs: drop stale "skeleton" wording and document jump_problem in the public API (#35)

- infra: default branch is still init/lowereddistributions-scaffold, not main (#36)

- Each backend should have its own page vs all in one (#40)

- get rid of KIT pages (#41)

- For using this tooling in i.e Turing we need things to be ad stable fitting a dist might be a problem but we need to investigate we might sometime have to i.e set the number of erlang compartments. (#42)

- working under AD (#43)

- Migrate the Composed and Modified lowering extensions into this package (lockstep pairs) (#51)

- Move AbstractLowering/AbstractChainTrick from export to src/public.jl (#52)

- Add AlgebraOfGraphics plots to every lowering tutorial (#68)

- composing-delays tutorial: show lowering of ComposedDistributions and ModifiedDistributions trees, not just convolution (#69)

- Enable the kit benchmark support: benchmark suite, workflows, and AD benchmarks in docs (#70)

- Replace the placeholder logo with a real one (#71)

- Benchmark lowered representations against direct in-framework specification (e.g. Erlang natively in Catalyst) (#72)

- Adaptive lower(d) must be AD-stable: Enzyme has to work on the Erlang path (#73)

- Design and implement update for lowered objects: refit parameters without rebuilding structure (#75)

- Composed lowering hard-casts to Float64, so lower(sequential(...)) cannot be differentiated (#97)

- compat: widen ConvolvedDistributions to admit 0.3 (#99)

Every release, including any older than those above, is listed on the [releases page](https://github.com/EpiAware/LoweredDistributions.jl/releases).
