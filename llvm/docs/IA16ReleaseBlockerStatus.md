# IA-16 release-blocker status

This document records the implementation state of
`agent/ia16-release-blockers` after the first full assertions-enabled build made
Clang, `llc`, LLD, MC, and the object utilities executable together. It is a
pre-acceptance engineering record, not a substitute for the external acceptance
archive.

The immutable branch to certify is:

```text
agent/ia16-release-blockers-acceptance
```

Resolve and record its exact SHA immediately before testing. Do not test a
moving development branch or infer a SHA from an older report.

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
Operation legalization now has a narrow target hook for that opaque state rather
than globally legalizing `i32` or disabling assertions.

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

The matrix includes independent negative cases on every earlier CPU and positive
controls on the required CPU.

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
  DOSBox-X.

These results establish that the previously blocked foreign OMF paths are now
reachable. They do not waive the complete acceptance protocol in
`IA16AcceptanceTesting.md`.

## Intentionally unsupported boundary

Segmented atomic accesses remain an explicit diagnosed unsupported feature. A
stable diagnostic is acceptable for this candidate; a crash, hang, or silently
non-atomic lowering is not.

## Required external rerun

Run `IA16AcceptancePrompt.md` against the exact immutable branch SHA. Preserve
all logs and artifacts, and report PASS, FAIL, SKIPPED, and UNAVAILABLE
separately. Do not merge the acceptance branch. Any source change after the run
starts invalidates that run and requires a new immutable candidate.
