# Watcom compatibility reference corpus (first package)

This directory holds the reproducible differential fixtures for
[issue #46](https://github.com/ChickenParts/llvm/issues/46), first package.
It records hypotheses and pending reference evidence. It does not claim
parity from successful compilation alone.

## How to read the status fields

Each fixture lists:

- `LLVM hypothesis`: what current IA-16 lowering is believed to do.
- `Watcom observation`: measured register/stack behavior, or `UNCOLLECTED`
  with the exact command that would collect it.
- `Difference`: explicit mismatch, unknown, or pending.

No green claim is made where `Watcom observation` is `UNCOLLECTED`.

## Pinned reference identities (to collect, not assumed)

Commands below pin the reference toolchain. Versions are recorded in
`pin-watcom-tools.txt` once the reference root is reachable. In this
sandboxed run the external root (`/home/blanham/watcom`) is not reachable
from the workspace-scoped tool transport, so identities remain
`UNCOLLECTED` and the exact commands are preserved for a host run.

- `wcc -v`, `wasm -?`, `wlink -?`, `wdis -?`, `wlib -?`
- `WATCOM`, `INCLUDE`, `PATH` settings used for the run
- Host `dosbox-x` identity for execution lanes

## Fixtures

- `preprocessor-keywords-fixture.c`: `__WATCOMC__` must stay undefined
  without an explicit tested profile; Watcom keywords (`far`, `near`,
  `huge`, `__watcall`, `_watcall`) map to address spaces / CCs.
- `watcall-scalar-args.c`: 1..5 `i16` args. Hypothesis: first four in
  AX, DX, BX, CX; fifth on stack with callee cleanup (`retw $2`).
- `watcall-multiword-args.c`: `i32`/`i64` args. Hypothesis: current
  `CC_IA16_WatCall` puts multiword values on the stack, registers only
  for `i16`. This is a hypothesis to compare against Watcom, not an
  oracle. Watcom may pack multiword values into register pairs.
- `watcall-returns.c`: `i8`/`i16` in AX, `i32` in DX:AX. `i64` split
  hypothesis is recorded as unknown pending disassembly.
- `near-far-pointers.c`: near (16-bit offset) vs far (32-bit seg:off)
  construction via `MK_FP` / `FP_SEG` / `FP_OFF`.
- `asm-observations/`: placeholder for `wdis` disassembly and
  register/stack traces. Empty except for the capture script contract.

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
