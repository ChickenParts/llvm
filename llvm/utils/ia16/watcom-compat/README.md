# Watcom compatibility reference corpus (first package)

This directory holds the reproducible differential fixtures for
[issue #46](https://github.com/ChickenParts/llvm/issues/46), first package.
It records measured reference evidence alongside hypotheses and pending work;
successful compilation alone does not establish parity.

## How to read the status fields

Each fixture lists:

- `LLVM hypothesis`: what current IA-16 lowering is believed to do.
- `Watcom observation`: measured register/stack behavior, or `UNCOLLECTED`
  with the exact command that would collect it.
- `Difference`: explicit mismatch, unknown, or pending.

No green claim is made where `Watcom observation` is `UNCOLLECTED`.

## Reference identities

Open Watcom WCC and WDIS were available for the measured i32 argument slice.
Their versions, binary hashes, exact compile command, and disassembly are in
`asm-observations/watcall-multiword.wdis.txt`. Other tool identities and
fixtures remain uncollected; commands below preserve the remaining collection
procedure.

- `wasm -?`, `wlink -?`, `wlib -?`
- `WATCOM`, `INCLUDE`, `PATH` settings used for the run
- Host `dosbox-x` identity for execution lanes

## Fixtures

- `preprocessor-keywords-fixture.c`: `__WATCOMC__` must stay undefined
  without an explicit tested profile; Watcom keywords (`far`, `near`,
  `huge`, `__watcall`, `_watcall`) map to address spaces / CCs.
- `watcall-scalar-args.c`: 1..5 `i16` args. Hypothesis: first four in
  AX, DX, BX, CX; fifth on stack with callee cleanup (`retw $2`).
- `watcall-multiword-args.c`: the measured small-model `unsigned long`
  arguments use AX:DX then BX:CX pairs; later scalars fill holes when a pair
  fits. If no pair is free, the 32-bit value and the remaining argument suffix
  use the stack. The `i64` case remains outside the measured scope.
- `watcall-returns.c`: the 32-bit result is low/high AX:DX (often written
  DX:AX); its return pair is measured in the multiword capture. The `i64`
  split hypothesis remains unknown.
- `near-far-pointers.c`: near (16-bit offset) vs far (32-bit seg:off)
  construction via `MK_FP` / `FP_SEG` / `FP_OFF`.
- `asm-observations/watcall-multiword.wdis.txt`: captured WCC output and
  per-function register, stack, return and cleanup notes.

## Differential procedure

1. Compile each fixture with the pinned `wcc` (small model, watcall).
2. Disassemble with `wdis` and record entry register use, stack layout,
   return registers, and callee/caller cleanup.
3. Compile the same fixture with this workspace Clang
   (`-target ia16-pc-msdos`) and compare.
4. Record mismatches in `differences.md`. Do not edit fixtures to hide
   a mismatch.

## Licensing

Compare encodings and behavior only. Do not copy Watcom implementation
source into LLVM.
