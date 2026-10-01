# NeXTSTEP legacy variadics and original-source acceptance

Continue the original-runtime CLI milestone by fixing #78 and compiling real
archived NeXT sources against the unchanged 3.1 SDK. Preserve the source archive,
SDK, guest runtime, shared configuration and unrelated emulator work.

- [ ] GPT-6-Luna Max reproduces #78 and implements maintained support for the
  legacy va_start builtin, with independent semantic/lowering/ABI regressions.
  Study original compiler behavior and M68k stack ABI; do not transplant code
  from the archived compiler into LLVM.
- [ ] Patty inventories original NeXTSrc/NeXTMach/NeXTROM components and prepares
  a maintained Ruby/Ninja consumer build for untouched cmds-42 echo and wc.
  Use GNU89 for their historical source dialect, without blanket diagnostics
  suppression, fake headers, runtime substitutes, or source patching.
- [ ] Coordinator builds candidate code only through Ninja and reviews both
  implementations. Parent-owned guest checks cover variadic mixed argument
  values, untouched echo output/no-newline behavior and wc known fixture counts.
  Compilation alone does not establish runtime or whole-platform acceptance.
- [ ] Commit and push each reviewed tranche; integrate through rebase, update
  the shared compiler incrementally, and repeat acceptance with its binaries.
- [ ] Record actual source/SDK/tool hashes, commands, diagnostics and guest
  receipts; track further evidenced gaps before broader userspace/kernel/GUI.

Implementation branch: work/nextstep-legacy-varargs. Original consumer helper:
work/nextstep-source-probe. Artifacts remain under /mnt/build/llvm/. The
coordinator alone runs Ninja and owns the independent oracle. Patty uses the
remaining initial $2 NeXT allowance and user-selected meta/contributor route;
no program timeout is authorized. Original source is an external input, never
vendored into LLVM by the helper.
