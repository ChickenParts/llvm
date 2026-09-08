# IA-16 testing and acceptance

This document defines the evidence required before
`agent/ia16-acceptance-candidate` may be fast-forwarded into
`agent/ia16-full-matrix`.

## Provenance

Acceptance applies to one immutable commit. The report must record the full SHA,
branch, remote URLs, clean status, submodule state, host OS/CPU/RAM/disk, build
configuration, tool versions, and SHA-256 hashes of the tested LLVM binaries.
A source, dependency, emulator, firmware, or configuration change requires a new
report.

## Required in-tree gates

Build LLVM, Clang, LLD, MC, object inspection, archive tools, and tests with
LLVM assertions enabled. Required gates are:

- all `llvm/test/CodeGen/X86/ia16` tests;
- every IA-16 MC and object-format test;
- all IA-16 Clang driver, preprocessor, Sema, and CodeGen tests;
- IA-16 LLD, archive, `llvm-objcopy`, and `llvm-readobj` tests;
- broad X86 CodeGen and MC before release acceptance;
- the segmented-memory property model at its default one million cases;
- `git diff --check` and a clean worktree.

A crash, assertion, verifier error, silent timeout, unexplained XFAIL, or
silently narrowed relocation is a failure.

## Compiler matrix

Exercise at least:

| Dimension | Values |
|---|---|
| CPU floor | 8086, 80186, 80286, 80386, 80486 in 16-bit mode |
| Memory model | tiny, small, medium, compact, large |
| Optimization | `-O0`, `-O1`, `-O2`, `-O3` stress, `-Os`, `-Oz` |
| Debug | none, line tables, full debug information |
| Integer width | 8, 16, 32, 64 bits, signed and unsigned |
| Floating point | soft-float helpers and every implemented x87 floor |

The canonical release matrix contains 1,800 cells: five CPU floors, five memory
models, six optimization levels, three debug modes, two object formats, and two
floating-point modes. A reduced development matrix is useful for diagnosis but
cannot produce release evidence.

The release compiler matrix uses provenance schema 3. Its `manifest.tsv` is
evidence, not merely a summary: every passing row must identify the retained
object, command log, disassembly, compiler-emitted assembly, and CPU-floor audit
log, with a positive byte count and SHA-256 digest for each artifact. Recorded
paths must resolve to the report directory, elapsed time must be finite and
non-negative, and provenance must bind `clang`, `llvm-mc`, `llvm-objdump`, and
`llvm-nm` to the binaries in the selected build directory. A missing, moved,
truncated, or modified artifact invalidates the run even when the matrix process
exited successfully.

For each cell the runner emits assembly from the same corpus and driver flags,
then reparses that assembly with `llvm-mc` using the cell's exact target triple
and `-mcpu` floor. Any assembler rejection fails the cell. This is the normative
opcode-floor audit: unlike a register-name scan, it catches 80386-only
instructions such as `sete %al`, `movzbw %al, %ax`, `bsfw %ax, %bx`, and
`shldw $1, %ax, %bx`, even though those spellings contain no 32-bit register.
The disassembly register scan remains a supplemental guard against 32-bit
operand/address forms and FS/GS use on pre-80386 cells.

For every model verify data/function pointer sizes and address spaces; direct and
indirect near/far calls; returns; varargs; structure passing; interrupt and all
implemented calling conventions; large/dynamic stack frames; spills; switch
lowering; inline assembly constraints; fixed/global registers; and compiler-rt
helper resolution.

The assembler must reject instructions above the selected CPU floor. In
particular, an 8086 selection must reject immediate `push`, `enter`, `leave`,
`pusha`, immediate three-operand `imul`, and 80386-only 0F-map instructions. An
80386 selection must reject BSWAP, XADD, CMPXCHG, INVLPG, INVD, WBINVD, and
CPUID. The 80486 floor must reject Pentium-only RDTSC, RDMSR, WRMSR, CMPXCHG8B,
and CR4 forms, and every instruction above the highest modeled processor must
remain an explicit diagnostic rather than silently assembling.

## Segmented pointers and memory

Test near, far, and huge nulls; casts; integer round trips; equivalent physical
aliases; arithmetic; comparisons; subtraction; static initializers; function
pointers; pointers in aggregates; boundary crossing; and foreign-produced
pointer values.

Test `memcpy`, `memcpy.inline`, `memmove`, `memset`, and `memset.inline` for
same- and cross-address-space operands, zero and 64 KiB lengths, volatile
operations, forward/backward overlap, segment aliases, 64 KiB boundary crossing,
and one-megabyte wrap.

Segmented atomics are currently an intentional unsupported case. They must fail
with the stable documented diagnostic. A crash, hang, or non-atomic lowering is
a failure.

## Object and linker gates

Use independent producers and consumers. Inspect relocations, records, linker
maps, and final bytes, not merely exit status. Cover ELF and OMF public/external
symbols, near/far calls, offset/segment pairs, genuine 32-bit fields, common/BSS,
groups, COMDAT/communal data, weak/alias records where supported, index growth,
FIXUPP splitting, exact 64 KiB BSS, large initialized segments, archives, and
mixed-producer libraries.

## Executable and runtime gates

Produce and execute:

- 512-byte MBR/boot sector with `55 aa` and deterministic marker;
- BIOS option ROM with size byte, zero checksum, valid entry, and marker;
- DOS `.COM` program;
- DOS MZ executables in every applicable model;
- mixed LLVM/Watcom and LLVM/MASM-family executables;
- a multi-segment application;
- near/far function-pointer and huge-pointer boundary probes;
- a DOS-extender probe where supported.

Use DOSBox-X, QEMU, 86Box, a second BIOS/boot emulator such as Bochs where
available, and real hardware for final smoke gates. Record machine, CPU, RAM,
BIOS hash, disk image hash, exact command/configuration, textual capture, exit
code, and expected/observed digest. Screenshots alone are not sufficient.

## Failure records

Classify each root cause as `COMPILER-FRONTEND`, `COMPILER-CODEGEN`,
`OBJECT-WRITER`, `LINKER`, `RUNTIME`, `EMULATOR`, `ENVIRONMENT`, `HARNESS`, or
`DOCUMENTED-UNSUPPORTED`. Preserve the original failure before minimizing it.
Record exact commands, inputs/outputs and hashes, matrix cell, first divergent
phase, expected and actual behavior, reproducibility, and evidence paths.

## Acceptance decision

`ACCEPT` requires every required in-tree, foreign-tool, executable, emulator,
and hardware gate to pass with none skipped. `CONDITIONAL` means the in-tree
candidate passes but named external gates are unavailable. Any reproducible
required failure is `REJECT`; broken provenance or harness execution is
`INVALID RUN`.
