# IA-16 release-blocker status

This document records the current engineering state of the IA-16 backend and
its strengthened retro X86 envelope. It is a source-status record, not a
substitute for project-level dogfooding or an immutable acceptance archive.

The active development lineage is:

```text
feature/ia16-retro-x86-completion
```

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
source-order scheduling for its small, overlapping register file. The pre-386
`MOVZX16rr8_PSEUDO` expansion writes AL last so Machine Copy Propagation cannot
erase the live byte copy through an implicit AX definition.

### Large far- and huge-pointer access

Far-data GEPs whose displacement exceeds signed 16-bit ModR/M range are
materialized as segment-preserving 16-bit offset arithmetic. Huge-pointer GEPs
use normalized 20-bit linear arithmetic. The segmented memory property model
covers typed operations, aliases, overlap direction, and one-megabyte wrap.

### Historical CPU floors through Pentium MMX

The assembler, CodeGen, and final encoder model the implemented generation
boundaries:

- 8086 baseline;
- 80186 immediate-count shifts/rotates, immediate push/IMUL, ENTER/LEAVE,
  PUSHA/POPA, INS/OUTS, and BOUND;
- 80286 protected-mode descriptor and machine-status operations;
- 80386 32-bit operand/address forms, MOVSX/MOVZX, BSF/BSR, bit-test family,
  SHLD/SHRD, SETcc, LFS/LGS, FS/GS forms, JECXZ, CWDE/CDQ, INSD/OUTSD,
  PUSHAD/POPAD, and RSM;
- 80486 BSWAP, XADD, CMPXCHG, INVLPG, INVD, WBINVD, and CPUID;
- Pentium RDTSC, RDMSR, WRMSR, CMPXCHG8B, and CR4;
- the original Pentium MMX packed-integer instruction set and EMMS;
- an explicit unsupported-above-Pentium-MMX boundary for later opcodes.

Clang accepts numeric, canonical, Pentium, and Pentium-MMX CPU spellings
natively. Pre-386 targets no longer advertise false i386 macros, and MMX inline
assembly constraints are enabled only when the MMX feature is active.

### C atomic capability contract

Clang advertises always-lock-free byte and word atomics only from 80486 onward,
where CMPXCHG and XADD complete the generic operation set. Earlier targets may
still lower a direct LLVM IR atomic exchange through XCHG, but do not make a
false type-wide C/C++ lock-free claim. IA-16 removes generic X86's 32-bit and
wider sync-CAS macros because ordinary `i32` remains split.

### Compiler-rt 64-bit division and modulo

The IA-16 signed helpers negate multiword values with one full-width
NOT/ADD/ADC chain. The previous alternating NEG/ADC sequence lost carry through
`0xffff` middle limbs. The unsigned helpers no longer place BP-relative locals
on top of saved SI/DI slots, which could corrupt their own state and restore bad
callee-saved registers. Source-level regressions cover both invariants and
adversarial multiword values.

### Release evidence integrity

The combined runners bind each compiler-matrix cell to its retained object,
compiler log, disassembly, emitted assembly, and CPU-floor audit log. Paths,
byte counts, SHA-256 digests, finite elapsed times, tool provenance, checkout
identity, and the complete Cartesian product are verified independently.

Every cell reparses compiler-emitted assembly with the selected build's
`llvm-mc` at the exact triple and CPU floor. This catches later-generation
instructions whose textual operands contain only byte or word registers.

## Dogfood matrices

The extended retro matrix contains 2,520 cells:

- seven CPU floors: 8086, 80186, 80286, 80386, 80486, Pentium, Pentium MMX;
- five memory models: tiny, small, medium, compact, large;
- six optimization levels: `-O0`, `-O1`, `-O2`, `-O3`, `-Os`, `-Oz`;
- three debug modes: none, line tables, full;
- ELF and OMF;
- default and soft-float modes.

The earlier 1,800-cell matrix through 80486 remains available for comparison
with retained evidence. The 2,520-cell runner is now the preferred development
and project-dogfood surface.

## Previously completed engineering evidence

Earlier immutable candidates completed assertions-enabled tool builds, IA-16
CodeGen and MC tests, Clang/LLD/object-format tests, compiler-rt archive linkage,
foreign OMF consumption, mixed LLVM/MASM-family linkage, and DOSBox-X execution.
Those results remain useful engineering evidence, but source changed afterward
and they are not a certification of this branch.

## Intentionally unsupported boundary

Segmented atomic accesses remain explicitly diagnosed as unsupported. A stable
diagnostic is acceptable until a real cross-segment atomic implementation
exists; a crash, hang, silently non-atomic lowering, or ordinary load/store
fallback is not.

## Remaining implementation work

The principal code cleanup still visible in the supported envelope is to expose
the native IA-16 MMX implementation through standalone `<mmintrin.h>` as well
as `<x86intrin.h>` without importing SSE2 assumptions. Further work should be
driven by project dogfooding, especially ChickenDOS and the blocked boot,
firmware, and retro-runtime consumers.

The full local matrix, foreign-toolchain interoperability, emulator execution,
and eventual hardware smoke tests remain the final confidence gates. Hardware
availability is deferred and is not treated as a source-code blocker for the
current integration work.
