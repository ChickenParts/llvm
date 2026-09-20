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

On 2026-09-20, the register-lowering checkpoint `5075f360367c` rebuilt with
Ninja and passed all seven existing focused driver/Sema/CodeGen tests, plus
independent caller-cleanup and constant BX/CX argument and DX return probes.
The added `ia16-watcom-register-abi.c` checks actual caller/callee transfers at
O0/O1/O2 with the machine verifier, including consumed DX results, argument
order and stack cleanup. All three runs pass. Negative controls removing each
of the BX, BX/CX and DX attributes from emitted IR each fail the assembly checks;
the unchanged IR passes.

This establishes only the tested 16-bit integer subset, not arbitrary register
ABI correctness or runtime interoperability. The follow-up type checks reject
non-16-bit integer parameters for explicit BX/BX-CX groups and non-16-bit
integer DX returns, in both pragma declaration orders. These forms previously
silently used incorrect registers or incomplete register groups. Regression
coverage checks narrow, wide, floating and aggregate arguments, unsupported
returns, and retained acceptance of supported integer forms. The build and
independent register/cleanup checks pass after this change. Supporting the
rejected forms still requires complete lowering and interoperability tests.

Remaining work includes:

- Extend caller/callee coverage to register pressure and calling-convention
  interactions; implement the unsupported argument/result types described above.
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
`clang/test/CodeGen/X86/ia16-watcom-aux.c`,
`clang/test/CodeGen/X86/ia16-watcom-register-abi.c` and
`clang/test/Driver/ia16-watcom-compat.c`. Reference-capture fixtures and ABI
hypotheses are under `llvm/utils/ia16/watcom-compat/`.

Local `.watcom-challenge` build products, toolchain binaries, independent
acceptance probes and Patty execution logs are not part of this source
checkpoint. Their historical results are evidence for the tested revision only.
