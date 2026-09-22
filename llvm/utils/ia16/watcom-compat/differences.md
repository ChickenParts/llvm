# Differential ABI evidence (first package)

The measured small-model i32 argument subset uses Open Watcom WCC 2.0 beta;
the exact disassembly and tool hashes are in
`asm-observations/watcall-multiword.wdis.txt`. Other `Watcom observation`
entries below remain `UNCOLLECTED`. LLVM hypotheses are not oracle truth.

## Scalar args (watcall-scalar-args.c)

- LLVM hypothesis: i16 args 1-4 in AX, DX, BX, CX; 5th on stack, callee
  cleans (`retw $2`, covered by `clang/test/CodeGen/X86/ia16-watcall.c`).
- Watcom observation: UNCOLLECTED (`wdis` of `wcc -ms` object pending).
- Difference: UNKNOWN — do not claim scalar parity until registers and
  cleanup match per function.

## Multiword args (watcall-multiword-args.c)

- LLVM before the change: split i32 parts were allocated as independent i16
  scalar slots, which could split a value across a register pair and misplace
  later arguments.
- Watcom observation: an unsigned long uses low/high AX:DX or BX:CX. Scalars
  take the first free register. If neither complete pair is free, the long and
  every later argument are passed on the stack; WCC's three-scalar, long,
  scalar fixture ends in `ret 6`.
- Difference: the mixed scalar/pair and whole-suffix spill cases are now
  matched and exercised in both directions by the mixed-runtime fixture. The
  `i64` and variadic cases remain outside this observation.

## Returns (watcall-returns.c)

- LLVM hypothesis: i16 in AX, i32 in DX:AX.
- Watcom observation: `m32_1` returns the 32-bit low/high words in AX/DX
  (high:low is often written DX:AX).
  The `i64` word order remains unrecorded for this slice.
- Difference: the measured 32-bit return agrees; `i64` remains unknown.

## Near/far pointers (near-far-pointers.c)

- LLVM hypothesis: near 16-bit, far 32-bit seg:off, MK_FP/FP_SEG/FP_OFF via
  builtins.
- Watcom observation: UNCOLLECTED.
- Known LLVM limitation: huge-pointer normalization is MVP (no automatic
  normalization); record as a difference if Watcom normalizes.

## Assembly capture contract (asm-observations/)

Each `*.wdis.txt` must contain: tool identity (`wcc`/`wdis` version lines),
exact command, source SHA-256, and per-function register/stack notes.
Missing files mean missing evidence, not passing tests.
