# NeXTSTEP legacy variadics and original-source acceptance

Continue the original-runtime CLI milestone by fixing #78 and compiling real
archived NeXT sources against the unchanged 3.1 SDK. Preserve the source archive,
SDK, guest runtime, shared configuration and unrelated emulator work.

- [x] GPT-6-Luna Max reproduces #78 and implements maintained support for the
  legacy va_start builtin, with independent semantic/lowering/ABI regressions.
  Study original compiler behavior and M68k stack ABI; do not transplant code
  from the archived compiler into LLVM.
- [x] Patty inventories original NeXTSrc/NeXTMach/NeXTROM components and prepares
  a maintained Ruby/Ninja consumer build for untouched cmds-42 echo and wc.
  Use GNU89 for their historical source dialect, without blanket diagnostics
  suppression, fake headers, runtime substitutes, or source patching.
- [x] Coordinator builds candidate code only through Ninja and reviews both
  implementations. Parent-owned guest checks cover variadic mixed argument
  values, untouched echo output/no-newline behavior and wc known fixture counts.
  Compilation alone does not establish runtime or whole-platform acceptance.
- [x] Commit and push each reviewed tranche; integrate through rebase, update
  the shared compiler incrementally, and repeat acceptance with its binaries.
- [x] Record actual source/SDK/tool hashes, commands, diagnostics and guest
  receipts; track further evidenced gaps before broader userspace/kernel/GUI.

Implementation branch: work/nextstep-legacy-varargs. Original consumer helper:
work/nextstep-source-probe. Artifacts remain under /mnt/build/llvm/. The
coordinator alone runs Ninja and owns the independent oracle. Patty uses the
remaining initial $2 NeXT allowance and user-selected meta/contributor route;
no program timeout is authorized. Original source is an external input, never
vendored into LLVM by the helper.

Acceptance, 2026-10-01: compiler fixes b1dffa6a6d77 (#78) and
ec2e97b8069d (#79), followed by helper 00cd56284a55, are integrated through
rebase and pushed to metachicken. The shared assertions-enabled compiler is
built at ec2e97b8069d; its fresh original utilities and mixed-argument probe
match independent candidate binaries and pass repeated guest output/status
checks. Fresh C and Objective-C SDK smokes also pass. Validation totals are
17 Clang tests, 110 M68k code-generation tests, nine linker tests, and twelve
helper path fixtures. Final receipt: nextstep-bringup/guest-runs/
original-source-candidate/shared-source-acceptance.json.

Patty 0.115.1 supplied the helper on henshaw/meta/contributor for $0.053348;
cumulative NeXT allowance use is $0.095923 of $2. Its external-read setup
prevented direct inventory, so the parent supplied the verified Ruby walk;
Patty #515 records this and the output-safety oracle findings. Luna Max
implemented compiler fixes and corrected helper path guards. The newly
evidenced missing floating comparison helper is tracked separately as LLVM
#80; double argument transfer does not claim floating arithmetic support.
