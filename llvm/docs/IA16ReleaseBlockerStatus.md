# IA-16 release-blocker status

This document summarizes the current engineering state after post-candidate
hardening. It is not release evidence and does not substitute for the archive
produced by `run-release-acceptance.py`. See `IA16CurrentStatus.md` for the dated
candidate identity and `IA16ReleaseAcceptance.md` for the normative policy.

## Closed implementation areas

The current implementation line contains substantial support for:

- frontend/backend DataLayout agreement for near, far, huge, and code pointers;
- explicit near and far code address spaces and model-dependent program space;
- IA-16 EFLAGS legalization without globally legalizing ordinary `i32`;
- corrected byte-register scheduling and copy propagation;
- segment-preserving far-data arithmetic and normalized huge-pointer arithmetic;
- CPU-floor modeling from 8086 through 80486, with a Pentium diagnostic
  boundary;
- 32-bit and 64-bit compiler-rt arithmetic helpers;
- GNU-compatible segmented ELF, OMF emission and consumption, DOS executable
  formats, and far-call relocation chains;
- schema-3 release-matrix evidence with retained object, log, assembly,
  disassembly, and CPU-audit artifacts;
- the IA-16 validating MC wrapper's direct `MCValue` definition dependency.

These source capabilities still require one exact-candidate acceptance run.
Earlier partial builds, reduced matrices, or results from ancestor commits are
engineering evidence only.

## Canonical release matrix

The release contract contains 1,800 cells:

- five CPU floors: 8086, 80186, 80286, 80386, 80486;
- five memory models: tiny, small, medium, compact, large;
- six optimization levels: `-O0`, `-O1`, `-O2`, `-O3`, `-Os`, `-Oz`;
- three debug modes: none, line tables, full;
- ELF and OMF;
- default and soft-float modes.

A reduced matrix is a development probe only. It cannot establish release
acceptance.

## Focused branch-56 evidence

The immediate `MCValue` incomplete-type build failure is closed at
`a9f0b329267fdd800b567df8dc8ba9758c0297f5`. GitHub Actions run `33597953870`
verified the exact parent and patch, passed all 34 IA-16 Python tests, configured
an assertions-enabled Release X86 build, compiled `X86MCCodeEmitter.cpp.o`, and
linked `libLLVMX86Desc.a` after completing all 470 target build steps.

That focused result proves the repaired X86 MC descriptor target builds. It does
**not** establish that the complete LLVM/Clang/LLD/MC toolchain, lit suites,
compiler matrix, foreign consumers, or runtime environments pass together.
Those are the current blocking evidence gaps.

The retained 86Box diagnostic record also does not establish a runtime pass. It
references a missing candidate branch and records identity, prerequisites,
emulator setup, configure, build, image creation, control checks, and execution
as skipped. A new 86Box run must be pinned to the accepted candidate SHA.

## Runtime policy

DOSBox-X, QEMU, and 86Box are required. 86Box is the full-system release gate
and is an acceptable substitute for requiring a physical-PC smoke test.
Physical hardware remains optional supplemental evidence. An absent physical
run is non-blocking; a configured physical run that fails is release-blocking.

## Intentionally unsupported boundary

Segmented atomic accesses remain an explicit diagnosed unsupported feature. A
stable diagnostic is acceptable for the current candidate; a crash, hang,
silently non-atomic lowering, or ordinary non-atomic access is not.

## Required before release

1. Cut one clean immutable candidate and record its exact SHA.
2. Complete a cold assertions-enabled LLVM/Clang/LLD/MC build.
3. Pass all focused and broad in-tree gates.
4. Pass all 1,800 compiler-matrix cells with schema-3 evidence.
5. Execute compiler-rt arithmetic vectors, not merely assemble and link them.
6. Pass Open Watcom/WLINK, JWlink, MASM-family, and GNU consumer matrices.
7. Pass DOSBox-X, QEMU, and a fully pinned 86Box machine configuration.
8. Review the resulting archive before fast-forwarding the exact tree into
   `ia16`.

Do not merge merely because source review and reduced development checks pass.
Only an evidence-backed `ACCEPT` verdict on the exact immutable candidate closes
the release gate.
