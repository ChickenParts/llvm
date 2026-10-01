# NeXTSTEP Objective-C CLI implementation plan

Tracking issue: https://github.com/ChickenParts/llvm/issues/14

## Goal and design

Continue the approved NeXTSTEP bring-up with a normally compiled Objective-C
command-line program using the untouched 3.1 SDK and original shared runtime.
Reuse the existing fragile NeXT-family code generator, original Object class
and SDK link path. The default GNUstep runtime currently emits COMDATs that
cannot be lowered to Mach-O; an explicit legacy runtime already emits native
objects and links. Validate its actual guest behavior before claiming ABI
compatibility or changing metadata layouts.

Use a target-specific driver default for the fragile ABI/runtime. Preserve
explicit runtime choices and modern Darwin/GNU defaults; reject unsupported
ABI choices when the evidence warrants it. Keep any further compiler/linker
changes tied to independently reproduced SDK or runtime failures.

## Tasks

- [x] Reproduce the normal-driver runtime-selection failure and independently
  compile/link a minimal original-SDK Object subclass with the legacy runtime.
- [ ] Fix NextStep's default runtime/ABI in `NextStep.h` and `NextStep.cpp`;
  add driver regression tests and modern/GNU controls before implementation.
- [ ] Extend `build-sdk.rb` with C-default `--language c|objc`, a separate
  `smoke-sdk.m`, correct language/source provenance and manifest regeneration.
- [ ] Exercise subclass/ivar initialization, an override calling super, a
  category method, class/instance messages and cleanup. Require checked results,
  an exact positive-argc marker and status zero through the original runtime.
- [ ] Add a strict OBJC guest receipt kind; retain STATIC/SDK behavior and
  verify absent/malformed markers and nonzero status fail acceptance.
- [ ] Independently review changes and run candidate/compiler/SDK/guest gates.
  Preserve failure receipts and the unrelated QEMU repair.
- [ ] Commit and push each reviewed tranche, integrate by rebase, update the
  shared compiler incrementally with Ninja and repeat normal-driver acceptance.

## Coordination and acceptance

Driver work uses `work/nextstep-objc` in the existing isolated worktree and
candidate build under `/mnt/build/llvm/`. GPT-6-Luna Max handles the bounded
driver task. Patty 0.115.1 uses the user-authorized meta/contributor route and
$2 initial allowance for the three smoke/helper files on
`work/nextstep-objc-smoke` in its own worktree. The coordinator alone builds
with Ninja, owns independent probes/guest execution and integrates commits.
Do not use program timeouts or substitute runtimes, copy SDK payload into
LLVM, or modify another contributor's active branch.

Parent-owned acceptance includes the original SDK media/input hashes,
normal-driver object/IR/link checks, focused regression tests and a disposable
original NeXTSTEP overlay with recorded tool hashes, visible marker and zero
shell status. Printing a marker alone is insufficient; review emitted metadata
and verify that each claimed runtime feature contributes to a checked result.
Shared-library creation, modern dyld, exceptions, ARC, Blocks, full framework
coverage, GUI and OPENSTEP remain separate milestones.
