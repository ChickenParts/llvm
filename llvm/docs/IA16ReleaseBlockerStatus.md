# IA-16 release-blocker status

This document records the current development state of the IA-16 backend after
post-candidate hardening. It is an engineering status record, not release
evidence and not a substitute for the archive produced by
`run-release-acceptance.py`.

The active development lineage is:

```text
feature/ia16-post-candidate-hardening-12
```

Do not certify that moving branch directly. Resolve a clean immutable candidate
branch and exact full SHA immediately before acceptance, then follow
`IA16AcceptancePrompt.md`. Any source change after the run starts invalidates
the run.

## Closed implementation blockers

### Frontend/backend DataLayout agreement

Clang and `Triple::computeDataLayout()` agree that every 32-bit segmented
pointer has 16-bit ABI alignment:

- default data pointers in compact and large models;
- default code pointers in medium and large models;
- explicit far data (AS3), huge data (AS4), and far code (AS6).

AS2 is the alloca address space, so stack objects remain near and BP-relative in
all memory models rather than becoming far FrameIndex values.

### Illegal target EFLAGS type

Ordinary `i32` remains illegal on IA-16 and is split into 16-bit words. Shared
X86 target DAG nodes may still carry the target-internal `i32` EFLAGS token.
Operation legalization has a narrow target hook for that opaque state rather
than globally legalizing `i32` or disabling assertions.

### Byte-register scheduler and copy propagation

IA-16 retains the corrected AX/BX/CX/DX byte-register constraints and uses
source-order scheduling for its small, overlapping register file. The
pre-386 `MOVZX16rr8_PSEUDO` expansion writes AL last so Machine Copy Propagation
cannot erase the live byte copy through an implicit AX definition.

### Large far- and huge-pointer access

Far-data GEPs whose displacement exceeds signed 16-bit ModR/M range are
materialized as segment-preserving 16-bit offset arithmetic. Huge-pointer GEPs
use normalized 20-bit linear arithmetic. The segmented memory property model
covers typed operations, aliases, overlap direction, and one-megabyte wrap.

### Historical CPU floors

The assembler and CodeGen now model the implemented generation boundaries:

- 8086 baseline;
- 80186 immediate-count shifts/rotates, immediate push/IMUL, ENTER/LEAVE,
  PUSHA/POPA, INS/OUTS, and BOUND;
- 80286 protected-mode descriptor and machine-status operations;
- 80386 32-bit operand/address forms, MOVSX/MOVZX, BSF/BSR, bit-test family,
  SHLD/SHRD, SETcc, LFS/LGS, FS/GS forms, JECXZ, CWDE/CDQ, INSD/OUTSD,
  PUSHAD/POPAD, and RSM;
- 80486 BSWAP, XADD, CMPXCHG, INVLPG, INVD, WBINVD, and CPUID;
- a diagnostic Pentium boundary for RDTSC, RDMSR, WRMSR, CMPXCHG8B, and CR4;
- an explicit unsupported-above-modeled boundary for later system operations.

The canonical release matrix currently certifies through 80486. Pentium is an
assembler diagnostic boundary, not yet a sixth compiler-matrix CPU.

### Compiler-rt 64-bit division and modulo

The IA-16 signed helpers now negate multiword values with one full-width
NOT/ADD/ADC chain. The previous alternating NEG/ADC sequence lost carry through
`0xffff` middle limbs. The unsigned helpers no longer place BP-relative locals
on top of saved SI/DI slots, which could corrupt their own state and restore bad
callee-saved registers. Source-level regressions cover both invariants and
adversarial multiword values.

### Release evidence integrity

The combined release runner binds every claimed compiler-matrix cell to the
actual retained object, compiler log, disassembly, emitted assembly, and
CPU-floor audit log. Paths, byte counts, SHA-256 digests, finite elapsed times,
tool provenance, checkout identity, and the complete Cartesian product are
verified independently.

Every cell reparses compiler-emitted assembly with the selected build's
`llvm-mc` at the cell's exact triple and CPU floor. This catches later-generation
instructions that contain only byte or word register spellings and therefore
escape a simple disassembly register scan.

## Canonical release matrix

The current release contract contains 1,800 cells:

- five CPU floors: 8086, 80186, 80286, 80386, 80486;
- five memory models: tiny, small, medium, compact, large;
- six optimization levels: `-O0`, `-O1`, `-O2`, `-O3`, `-Os`, `-Oz`;
- three debug modes: none, line tables, full;
- ELF and OMF;
- default and soft-float modes.

A reduced matrix is a development probe only. It cannot establish release
acceptance.

## Previously completed pre-acceptance evidence

Earlier immutable candidates completed assertions-enabled tool builds, IA-16
CodeGen and MC tests, Clang/LLD/object-format tests, compiler-rt archive linkage,
foreign OMF consumption, mixed LLVM/MASM-family linkage, and DOSBox-X execution.
Those results remain useful engineering evidence, but they predate the current
hardening branch and do not certify its changed source.

## Intentionally unsupported boundary

Segmented atomic accesses remain an explicit diagnosed unsupported feature. A
stable diagnostic is acceptable for the current candidate; a crash, hang,
silently non-atomic lowering, or ordinary non-atomic access is not.

## Required before release

Cut a clean immutable candidate from the current hardening lineage and run the
complete procedure in `IA16AcceptancePrompt.md`. Required evidence includes:

- a cold assertions-enabled LLVM/Clang/LLD/MC build;
- all focused and broad in-tree gates;
- all 1,800 compiler-matrix cells with schema-3 evidence;
- compiler-rt arithmetic execution vectors, not assembly and linkage alone;
- Watcom, JWlink, MASM-family, and GNU consumer matrices;
- DOSBox-X, QEMU, 86Box, and final real-hardware probes where required;
- PASS, FAIL, SKIPPED, and UNAVAILABLE reported separately.

Do not merge merely because source review and reduced development checks pass.
Only an evidence-backed `ACCEPT` verdict on the exact immutable candidate closes
the release gate.
