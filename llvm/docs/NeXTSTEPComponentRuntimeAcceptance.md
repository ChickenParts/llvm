# Original component runtime expansion

## Scope and implementation plan

This batch implements #82's existing original-library/runtime coverage plan.
Two independent O1 fixtures exercise the complete rebuilt PROF library through
ordinary `clang -pg` driver linking. They use the original SDK declarations,
translated GCRT0, rebuilt `libsys_p.a` and toolchain-queried compiler-rt.
The existing original sources, SDK and historical Makefiles stay unchanged.
No GNUstep or replacement stream/runtime implementations are introduced.

- [ ] Memory streams: add `streams-original-runtime-smoke.c` and
  `LibsysProfStreamsRuntimeTargets.cmake`. Check literal read/write results,
  position/seek behavior and supported EOF/close operations. Require a link
  map proving the selected definitions come from rebuilt stream objects.
- [ ] Objective-C: add `objc-original-runtime-smoke.m` and
  `LibsysProfObjcRuntimeTargets.cmake`. Check supported inheritance/super,
  categories, repeated dispatch, selector introspection, nil messaging and
  object lifecycle through the archived runtime. Reuse the maintained
  original metadata adapter and validate the selected runtime objects.
- [ ] Root includes both leaf modules in the existing top-level overlay,
  reviews isolated implementation commits, and runs the maintained Ninja
  targets against the shared compiler. Reject undefined symbols or dynamic
  library imports; preserve original source/SDK fingerprints.
- [ ] Run both exact executables in a fresh disposable NeXTSTEP guest.
  Require explicit fixture check counts, zero failures and shell exit zero.
  Freeze payload hashes, driver/map receipts and visible result evidence.
- [ ] Rebase validated branch work into `metachicken`, push every commit,
  update the shared compiler incrementally, and refresh #82's evidence.

All builds and guest artifacts stay under `/mnt/build/llvm/`. Each agent owns
its private worktree/build; root owns integration and the guest. Existing
accepted guests and evidence remain intact. Compilation or packaging alone
does not satisfy the runtime checkboxes or imply full library API coverage.

## Acceptance results

Results will be recorded here after independent execution. Full OS and
WindowServer acceptance remain separate #97/#98 workstreams.
