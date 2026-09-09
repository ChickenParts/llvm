# Metachicken integration plan

Goal: consolidate maintained fork work, merge current upstream main, and publish
metachicken as the local and GitHub default branch, as requested by Bryce.

Use merge commits to preserve contributor history. Start from
7f3255234427 (integration/chickendos-ia16-m68k), which already contains fork main,
ia16, integration/chickenos-m68k, and ChickenPXE repairs. Preserve other worktrees.

- [x] Inspect branches, recent commits, root instructions, and coordination issues.
- [x] Audit remaining feature tips for substantive changes; record superseded branches.
- [x] Merge OMF addends, Macintosh bootstrap, platform plans, Objective-C spelling,
      and outstanding IA16 fixes; resolve conflicts by inspecting both changes.
- [x] Fetch and merge upstream main; retain target functionality across API changes.
- [ ] Build affected compiler/linker targets and run focused regression suites.
- [ ] Independently review integration, record exact tests and remaining limitations.
- [ ] Push metachicken, set GitHub default branch, and update local checkout/tracking.

No release-acceptance claim is implied by consolidation. Issue #26 requires broader
IA16 execution and external-consumer evidence than compiler regression tests.

## Integrated inputs

- Fork main: c5ed17f3cc7e, already in the starting integration.
- ChickenDOS/ChickenPXE/M68k integration: 7f3255234427.
- External OMF addends: 5377da290da3.
- Teratoma Objective-C spelling: 5e5e0f2a367e.
- Macintosh bootstrap: 336756bb66bc; platform plans: 699f52f10ccb.
- IA16 post-build repairs through branch 61: 89228dbc9336.
- Upstream main: e4833173af64 (September 9, 2026), merge f4dc50395129.
- SSO correctness d8515d15d2ac and final audit fe734dcb920f, reconciled and
  materialized at 1d8b415a8592 before combining with upstream.

Earlier SSO final-validation and correctness reconciliation commits have identical
full trees. Historical export, probe, automation and diagnostics branches are
coordination artifacts rather than additional maintained implementations. Older
IA16 overlap/MMX/release-evidence branches have later equivalents in integration.

## Validation in progress

- Macintosh Python tooling: 259 tests pass; generated API check passes.
- IA16 harness unit tests: 46 tests pass (includes expected rejection fixtures).
- Assertions build: X86, ARM, PowerPC, experimental M68k; Clang and LLD.
- Full compiler/lit results will be recorded after the combined tree builds.
