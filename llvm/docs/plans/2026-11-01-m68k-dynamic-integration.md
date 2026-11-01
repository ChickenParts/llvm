# M68k ELF dynamic-linking correction and qualification

**Goal:** Correct issues #284–#288 without modifying consumer sources or
weakening the existing static or NeXT Mach-O paths.

**Baseline:** `c230299c1bfa`; #282's byte-swap and X-flag fixes are already
integrated and available in the shared toolchain.

## Ownership and dependencies

- #285 owns LLVM PIC global, local, constant-pool and jump-table addressing.
  GNU relocation numbers 10–12 identify GOT slots, not symbol-minus-GOT
  addresses. Object writers must retain symbols where section-symbol folding
  loses the identity required to populate a slot.
- #284 owns LLD ELF dynamic output, GOT/PLT writers and relocation handling.
  It must use the same GNU GOT-slot interpretation as #285. Removing the
  shared/PIE rejection alone does not satisfy the issue.
- #286–#288 own native traps, GNU statement separators and relocation spelling
  compatibility. Changes must preserve existing LLVM spellings and the
  historical NeXT assembly dialect.
- The coordinator reviews changes, combines them by rebasing, runs consumer
  link checks and updates the shared build only after feature validation.

## Acceptance sequence

- [ ] Reproduce each report with the baseline and add a regression that fails
  for the reported reason.
- [ ] #285: verify a loaded GOT pointer rather than a slot address, including
  static, hidden and external symbols and nonzero source offsets. Compare
  emitted relocations and linked slots with GNU tools.
- [ ] #286: verify illegal instruction bytes and absence of an abort call,
  including compilation of an abort implementation.
- [ ] #287: verify that semicolon-separated global/type/CFI/label statements
  define the symbol, while supported comments remain comments.
- [ ] #288: compare GNU and LLVM relocation spellings, widths and PC addends;
  assemble unchanged mlibc assembly when available.
- [ ] #284: check shared and PIE headers, dynamic tags, relative and symbol
  relocations, lazy/eager PLT/GOTPLT contents and static/dynamic TLS handling.
  Preserve existing static-link regressions and useful overflow diagnostics.
- [ ] Independently review patches, rerun M68k CodeGen, MC and LLD tests,
  and check the #282 regressions against the combined compiler.
- [ ] Replay mlibc compile/link commands into separate outputs. Keep consumer
  builds and sources unchanged; record source/tool hashes and distinguish
  original sources from existing consumer workarounds.
- [ ] Integrate reviewed commits onto metachicken, push, rebase the clean shared
  source and update the shared toolchain incrementally with Ninja.
- [ ] Report actual validation and leave ChickenOS guest acceptance open until
  its loader executes the LLD-linked libc.so/ld.so and hello program.

## Build and evidence constraints

Use private Ninja targets and unchanged shared-build objects for bounded feature
validation. Do not reconfigure or rebuild the shared directory concurrently.
Preserve immutable NeXT compiler and input receipts. Record tests actually run;
compile/link success is not guest runtime acceptance.
