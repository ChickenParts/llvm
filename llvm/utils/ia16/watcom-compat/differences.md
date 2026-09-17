# Differential ABI evidence (first package)

No reference behavior has been measured in this run: the external Watcom
root is unreachable from the workspace-scoped tool transport, so every
`Watcom observation` below is `UNCOLLECTED`. The LLVM side is a hypothesis
read from `X86CallingConv.td` / `X86ISelLoweringCall.cpp`, not oracle truth.

## Scalar args (watcall-scalar-args.c)

- LLVM hypothesis: i16 args 1-4 in AX, DX, BX, CX; 5th on stack, callee
  cleans (`retw $2`, covered by `clang/test/CodeGen/X86/ia16-watcall.c`).
- Watcom observation: UNCOLLECTED (`wdis` of `wcc -ms` object pending).
- Difference: UNKNOWN — do not claim scalar parity until registers and
  cleanup match per function.

## Multiword args (watcall-multiword-args.c)

- LLVM hypothesis: i32/i64 on stack (`CCIfType<[i32], CCAssignToStack>`).
- Watcom observation: UNCOLLECTED. Suspected difference: Watcom likely uses
  register pairs for 32-bit values; this must be measured.
- Difference: HYPOTHESIZED MISMATCH — current lowering is explicitly not a
  complete ABI oracle. Changing it without `wdis` evidence is forbidden.

## Returns (watcall-returns.c)

- LLVM hypothesis: i16 in AX, i32 in DX:AX.
- Watcom observation: UNCOLLECTED.
- Difference: UNKNOWN (i64 word order unrecorded on both sides).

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
