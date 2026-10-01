# NeXTSTEP Objective-C CLI implementation plan

Tracking issue: https://github.com/ChickenParts/llvm/issues/14

## Goal and design

Continue the approved NeXTSTEP bring-up with a normally compiled Objective-C
command-line program using the untouched 3.1 SDK and original shared runtime.
Reuse the existing fragile NeXT-family code generator, original Object class
and SDK link path. The initial default GNUstep runtime emitted COMDATs that
could not be lowered to Mach-O; the explicit legacy runtime emitted native
objects and linked. Validate its actual guest behavior before claiming ABI
compatibility or changing metadata layouts.

Use a target-specific driver default for the fragile ABI/runtime. Preserve
explicit runtime choices and modern Darwin/GNU defaults; reject unsupported
ABI choices when the evidence warrants it. Keep any further compiler/linker
changes tied to independently reproduced SDK or runtime failures.

## Tasks

- [x] Reproduce the normal-driver runtime-selection failure and independently
  compile/link a minimal original-SDK Object subclass with the legacy runtime.
- [x] Fix NextStep's default runtime/ABI in `NextStep.h` and `NextStep.cpp`;
  add driver regression tests and modern/GNU controls before implementation.
- [x] Extend `build-sdk.rb` with C-default `--language c|objc`, a separate
  `smoke-sdk.m`, correct language/source provenance and manifest regeneration.
- [x] Exercise subclass/ivar initialization, an override calling super, a
  category method, class/instance messages and cleanup. Require checked results,
  an exact positive-argc marker and status zero through the original runtime.
- [x] Add a strict OBJC guest receipt kind; retain STATIC/SDK behavior and
  verify absent/malformed markers and nonzero status fail acceptance.
- [x] Independently review changes and run candidate/compiler/SDK/guest gates.
  Preserve failure receipts and the unrelated QEMU repair.
- [x] Commit and push each reviewed tranche, integrate by rebase, update the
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

## Validated candidate and remaining scope

The complete Objective-C smoke passed against the original 3.1 runtime with
`LLVM-NEXTSTEP-OBJC-PASS argc=1` and shell status zero. Nine focused driver
tests and nine focused M68k/NeXT/header-symbol linker tests pass. The original
SDK header-priority fixture reproduces the prior resource-header collision.

Guest debugging with the original Developer CD debugger identified the startup
crash in `getmachheaders`: LLD emitted `__mh_execute_header` as ABS zero while
the mapped header starts at 0x2000. The target-specific fix preserves absolute
symbol semantics and honors custom PAGEZERO sizes. No SDK or guest runtime
substitute was used. Failure and passing receipts remain under
`/mnt/build/llvm/nextstep-bringup/guest-runs/`.

Original SDK variadic-function definitions remain a separate gap tracked in
https://github.com/ChickenParts/llvm/issues/78: its
`va_start` uses `__builtin_next_arg`, which Clang currently rejects as unknown.
The reproduced diagnostic is saved in `objc-probe/legacy-variadic-gap.log`.
Calling the original runtime printf is covered; defining legacy variadic
functions, complete Objective-C/C++ ABI coverage, framework/GUI support and
shared-library creation are not established by this smoke.

Patty completed the scoped harness task on meta/contributor for gateway-settled
$0.042575 of the authorized $2. Writable trust/conversation-state setup friction
was reported at https://github.com/ChickenParts/Patty/issues/513; no startup
retry consumed provider calls. Independent review and parent-owned acceptance
followed the generated edits.

Fresh shared-toolchain acceptance also passed: the assertions-on compiler
passed all 18 focused driver/linker tests, and C and Objective-C each printed
their expected marker with observed shell status zero. Passing receipts are
`guest-runs/objc-shared/evidence.json` and
`guest-runs/objc-shared-c/evidence.json`, with the screenshot
`guest-runs/objc-shared/shared-execution.png`. The tested compiler revision is
`b92a34d4d7e6`; later documentation changes do not alter compiler behavior.
