# IA-16 release-blocker status

This document records the implementation and release-hardening state of the
current IA-16 line. It is a pre-acceptance engineering record, not a substitute
for the external acceptance archive.

## Current immutable candidate

The branch to certify is:

```text
agent/ia16-release-candidate-20260824
```

Resolve and record its exact full SHA immediately before testing, then confirm
that the remote branch still resolves to that SHA. The branch must never be
repointed. If any fix is required, create a new revision-suffixed candidate and
rerun the complete protocol in `IA16AcceptancePrompt.md`.

The candidate is cut from the final
`feature/ia16-release-evidence-schema-hardening` head after the acceptance
protocol and its regression tests are committed.

## Superseded branches

The following historical branches are not certifiable and must not be used by a
new acceptance run:

- `agent/ia16-release-blockers-acceptance`;
- `agent/ia16-post-acceptance-candidate`;
- `agent/ia16-acceptance-candidate`; and
- `agent/ia16-full-matrix`.

They predate later source or evidence-hardening work. Their refs are retained
only for history; a branch name containing `acceptance`, `candidate`, or
`full-matrix` is not evidence of currency.

## Closed blockers

### RC-DL: frontend/backend DataLayout disagreement

Clang and `Triple::computeDataLayout()` now agree that every 32-bit segmented
pointer has 16-bit ABI alignment:

- default data pointers in compact and large models;
- default code pointers in medium and large models;
- explicit far data (AS3), huge data (AS4), and far code (AS6).

The DataLayout also specifies AS2 as the alloca address space. Stack objects
therefore remain near and BP-relative in compact and large models rather than
becoming 32-bit default-data FrameIndex values.

A driver-to-object regression compiles real C through the backend in tiny,
small, medium, compact, and large models for both ELF and OMF. This is
intentionally stronger than separate frontend and backend string tests.

### Illegal target EFLAGS type

Ordinary `i32` remains illegal on IA-16 and is split into 16-bit words. Shared
X86 target DAG nodes may still carry the target-internal `i32` EFLAGS token.
Operation legalization now has a narrow target hook for that opaque state
rather than globally legalizing `i32` or disabling assertions.

The minimized global-byte-load, zero-extension, and comparison case is covered
at `-O0` and optimized settings.

### Byte-register scheduler failure

IA-16 retains the corrected AX/BX/CX/DX byte-register constraints and uses
source-order scheduling for its small, heavily overlapping register file. The
global X86 pressure-resource model is unchanged; no 32- or 64-bit X86
workaround was retained.

### Large far-pointer structure access

Far-data GEPs that exceed the signed 16-bit ModR/M displacement range are
materialized as segment-preserving 16-bit offset arithmetic before instruction
selection. Huge-pointer GEPs continue to use normalized 20-bit linear
arithmetic.

### Historical CPU floors

The assembler and CodeGen now enforce the implemented CPU floors, including:

- 80186: immediate-count shifts/rotates, immediate push/IMUL, ENTER/LEAVE,
  PUSHA/POPA, INS/OUTS, and BOUND;
- 80286: protected-mode system and descriptor instructions;
- 80386: 32-bit operand/address forms, MOVSX/MOVZX, BSF/BSR, bit-test family,
  SHLD/SHRD, SETcc, LFS/LGS, FS/GS forms, JECXZ, CWDE/CDQ, INSD/OUTSD, and
  PUSHAD/POPAD.

The matrix includes independent negative cases on every earlier CPU and
positive controls on the required CPU.

### Release-evidence schema mismatch

The compiler matrix now records object, log, and disassembly sizes and SHA-256
hashes. The combined release verifier accepts exactly that extended schema and
rejects:

- missing, duplicate, reordered, or unexpected columns;
- missing, duplicated, fabricated, or reordered matrix cells;
- forged summary paths or tool provenance;
- non-regular, symlinked, missing, empty, resized, or rehashed retained
  artifacts; and
- a harness archive that differs from its report directory.

The release handoff now invokes `run-release-acceptance.py`, which combines the
in-tree harness and the retained 2,880-cell compiler matrix against the same
pinned checkout. Direct execution of the lower-level harness is development
evidence only.

## Local pre-acceptance completed

The repaired source tree passed these local gates before the immutable branch
was prepared:

- assertions-enabled LLVM/Clang/LLD tool build;
- complete IA-16 CodeGen suite;
- every IA-16-specific MC test;
- every IA-16-specific Clang, driver, preprocessor, Sema, LLD, archive,
  object-reader, object-copy, and OMF unit test;
- broad X86 CodeGen and MC suites after the target-local cleanup;
- ordinary C compilation across four CPU floors, five memory models, five
  optimization levels, and both ELF and OMF (200 cells);
- emitted-opcode audit of all pre-386 corpus objects;
- compiler-rt IA-16 builtins archive build and symbol-coverage check;
- compiler-rt linkage in all five memory models;
- LLVM OMF consumed by Open Watcom WLINK and JWlink;
- MASM-family and JWasm/UASM objects mixed with LLVM objects, linked by foreign
  linkers, and executed under DOSBox-X;
- MASM entry -> LLVM C bridge -> Open Watcom `__cdecl` function, executed under
  DOSBox-X;
- all eight focused matrix-manifest integrity regressions; and
- all ten combined-wrapper success and tamper-rejection regressions.

These results establish that the previously blocked foreign OMF and release
evidence paths are reachable. They do not waive the complete immutable
acceptance protocol in `IA16AcceptanceTesting.md`.

## Intentionally unsupported boundary

Segmented atomic accesses remain an explicit diagnosed unsupported feature. A
stable diagnostic is acceptable for this candidate; a crash, hang, or silently
non-atomic lowering is not.

## Required external rerun

Run `IA16AcceptancePrompt.md` against the exact immutable candidate branch and
SHA. Preserve all logs and artifacts, and report PASS, FAIL, SKIPPED, and
UNAVAILABLE separately. Do not merge or repoint the candidate. Any change after
the run starts invalidates that run and requires a new candidate and complete
rerun.
