# Experimental Watcom compatibility draft

This is an **incomplete source checkpoint**, preserved on
`work/watcom-compat-patty-20260915`. It is not full Open Watcom parity and is
not ready for integration into `metachicken`. Tracking issue:
https://github.com/ChickenParts/llvm/issues/46.

## Intended profile

The draft adds opt-in `-fwatcom-compat` and `-fno-watcom-compat` flags for IA-16
and parsing/semantic handling of a subset of `#pragma aux`. Language standard
selection remains separate. The profile does not define Watcom identity macros.

The intended subset includes caller/routine stack cleanup, argument groups
`parm [bx]` and `parm [bx] [cx]`, `value [dx]`, `modify [si]`, symbol-name strings,
underscored spellings, and forward/backward declarations. Inline assembly bodies
and other unimplemented clauses require explicit diagnostics rather than silent
acceptance. The source and tests are drafts of these behaviors, not a blanket
support claim.

## Validation and remaining gaps

Before the latest register-lowering edits, Clang and the required tools built,
seven focused driver/Sema/CodeGen tests passed, and independent annotation and
caller-stack-cleanup probes passed. Those tests did not establish arbitrary
register ABI correctness: separate probes showed DX returns still used AX and
BX/CX arguments still used AX/DX.

The latest draft adds explicit BX/CX argument and DX return remapping in the
IA-16 backend, with associated frontend attributes. Its rebuild was interrupted;
these edits have **not passed the independent register-ABI acceptance checks**.
Earlier passing results must not be treated as validation of this later tree.

Remaining work includes:

- Rebuild and test current caller/callee register remapping, including consumed
  return values, register pressure and calling-convention interactions.
- Compare supported cases with real Watcom output and run mixed-toolchain
  caller/callee tests with stack and register sentinels.
- Audit clobber-mask ownership/lifetime and register aliases.
- Validate redeclarations, late pragmas, serialization and attribute printing.
- Ensure unsupported forms are rejected and documentation matches actual
  supported behavior.

Full C++ binary ABI, far-model runtime expansion, debugger/tooling parity,
DOS32/DJGPP and native-on-DOS LLVM are not established by this package.

## Tests and reference material

Draft regression tests are under `clang/test/Sema/ia16-watcom-aux*.c`,
`clang/test/CodeGen/X86/ia16-watcom-aux.c` and
`clang/test/Driver/ia16-watcom-compat.c`. Reference-capture fixtures and ABI
hypotheses are under `llvm/utils/ia16/watcom-compat/`.

Local `.watcom-challenge` build products, toolchain binaries, independent
acceptance probes and Patty execution logs are not part of this source
checkpoint. Their historical results are evidence for the tested revision only.
