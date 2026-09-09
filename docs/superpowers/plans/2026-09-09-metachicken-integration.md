# Metachicken integration plan

Goal: consolidate maintained fork work, merge current upstream main, and publish
metachicken as the local and GitHub default branch, as requested by Bryce.

Use merge commits to preserve contributor history. Start from
7f3255234427 (integration/chickendos-ia16-m68k), which already contains fork main,
ia16, integration/chickenos-m68k, and ChickenPXE repairs. Preserve other worktrees.

- [x] Inspect branches, recent commits, root instructions, and coordination issues.
- [ ] Audit remaining feature tips for substantive changes; record superseded branches.
- [ ] Merge OMF addends, Macintosh bootstrap, platform plans, Objective-C spelling,
      and outstanding IA16 fixes; resolve conflicts by inspecting both changes.
- [ ] Fetch and merge upstream main; retain target functionality across API changes.
- [ ] Build affected compiler/linker targets and run focused regression suites.
- [ ] Independently review integration, record exact tests and remaining limitations.
- [ ] Push metachicken, set GitHub default branch, and update local checkout/tracking.

No release-acceptance claim is implied by consolidation. Issue #26 requires broader
IA16 execution and external-consumer evidence than compiler regression tests.
