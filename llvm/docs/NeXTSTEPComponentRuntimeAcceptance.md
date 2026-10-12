# Original component runtime expansion

## Scope and implementation plan

This batch implements #82's existing original-library/runtime coverage plan.
Two independent O1 fixtures exercise the complete rebuilt PROF library through
ordinary `clang -pg` driver linking. They use the original SDK declarations,
translated GCRT0, rebuilt `libsys_p.a` and toolchain-queried compiler-rt.
The existing original sources, SDK and historical Makefiles stay unchanged.
No GNUstep or replacement stream/runtime implementations are introduced.

- [x] Memory streams: add `streams-original-runtime-smoke.c` and
  `LibsysProfStreamsRuntimeTargets.cmake`. Check literal read/write results,
  position/seek behavior and supported EOF/close operations. Require a link
  map proving the selected definitions come from rebuilt stream objects.
- [x] Objective-C: add `objc-original-runtime-smoke.m` and
  `LibsysProfObjcRuntimeTargets.cmake`. Check supported inheritance/super,
  categories, repeated dispatch, selector introspection, nil messaging and
  object lifecycle through the archived runtime. Reuse the maintained
  original metadata adapter and validate the selected runtime objects.
- [x] Root includes both leaf modules in the existing top-level overlay,
  reviews isolated implementation commits, and runs the maintained Ninja
  targets against the shared compiler. Reject undefined symbols or dynamic
  library imports; preserve original source/SDK fingerprints.
- [x] Run both exact executables in a fresh disposable NeXTSTEP guest.
  Require explicit fixture check counts, zero failures and shell exit zero.
  Freeze payload hashes, driver/map receipts and visible result evidence.
- [x] Rebase validated branch work into `metachicken`, push every commit,
  update the shared compiler incrementally, and refresh #82's evidence.

All builds and guest artifacts stay under `/mnt/build/llvm/`. Each agent owns
its private worktree/build; root owns integration and the guest. Existing
accepted guests and evidence remain intact. Compilation or packaging alone
does not satisfy the runtime checkboxes or imply full library API coverage.

## Acceptance results

The complete source-built PROF archive (862 members) links both fixtures without
undefined symbols or SDK dynamic-library imports. The host map checker selects
11 original stream symbols; the Objective-C checker selects `objc-msg.o`,
`Object.o`, and seven bare `mcount` relocations supplied by `gmon.o`.

The fresh disposable guest in
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-component-runtime-20261012`
passed all 34 revised memory-stream checks with shell status zero. Its exact
payload SHA256 is
`8de3fc447a92b9f1891b0a0ac976dbfd581203a564e94925b8ab941261afeac5`.
The checks cover original buffer content retention, not VM truncation extent.

Objective-C now passes all 32 checks with shell status zero after rebuilding
all original PROF objects with the corrected compiler and linker. Its exact
payload SHA256 is
`0d0df340980f10d33adc71280d879f6aa7a03fd3add7d6a8dd62290ea29d6d10`.
Guest extraction matches that hash; its fresh profiling output is 51362 bytes.
The screenshot `all-rebuilt-result.png` and paused `disk-frozen.raw` preserve
both successful markers. Earlier failed runs and their stale profiling output
are retained as diagnosis evidence, not accepted profiling results.

The #130 fixes emit and preserve `__OBJC,__selector_strs`; cstring pooling keeps
its segment/section identity and independent deduplication. The five focused
Clang/LLD regressions pass, including NeXT/Darwin emission, legacy empty module,
selector pool deduplication and reference resolution, and existing cstring
alignment/deduplication. The host fixture checker rejects missing or misplaced
selector sections. Rebuild existing Objective-C objects together to avoid
mixing legacy cstring metadata with the corrected selector pool.

The full original build also exercised a corrected resource-directory option
forwarding path in the maintained PROF gmon CMake helper.

Patty 0.122.0 reviewed the fixture packet for $0.013889 within the authorized
$0.25 cap. Findings were checked against original implementations: labels and
lifecycle checks were corrected, while the flush-return and stale-pointer
claims were rejected with original-source evidence. No runtime bypass was
introduced. Patty routing reproduction was added to existing Patty #524.

Full OS and WindowServer acceptance remain separate #97/#98 workstreams.

## Shared consumer rollout

`metachicken` at `2c88e422345c` was pushed after the exact guest checks. The
shared source was rebased to it and Ninja rebuilt Clang/LLD in 48 actions.
The three targeted selector/module regressions pass with the shared compiler;
IA16 and M68k builtin queries still resolve to its own runtime archives.
Rebuilding both fixtures and the complete original PROF package with the
shared compiler produces the same guest-tested executable hashes above.
#82 remains open for broader original-source coverage, while this batch is
accepted.
