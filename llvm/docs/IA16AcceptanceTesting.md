# IA-16 testing and acceptance

This document defines the evidence required before a designated immutable
IA-16 release candidate may be fast-forwarded into `ia16`.

## Candidate lifecycle

Acceptance applies to one immutable branch at one immutable commit:

1. Finish all source, test, harness, and documentation changes on the current
   development/hardening line.
2. Record the new candidate branch name in `IA16ReleaseBlockerStatus.md`.
3. Create that branch at the final development commit.
4. Supply the full lowercase 40-digit SHA separately with the handoff.
5. Never repoint the candidate branch after publication.

Any source, test, harness, documentation, dependency, emulator, firmware, or
configuration change invalidates the evidence. Fixes require a new candidate
branch and a complete rerun; use a new dated or revision-suffixed name rather
than moving the old ref.

Historical matrix, development, and acceptance branches are not evidence merely
because their names contain `candidate`, `acceptance`, or `full-matrix`.

## Canonical release runner

The only canonical release entry point is:

```text
llvm/utils/ia16/run-release-acceptance.py
```

It combines the in-tree acceptance harness with the retained compiler matrix
and verifies both evidence sets against one pinned checkout. Running
`run-acceptance.py` or `ia16-tests/run-matrix.py` alone is useful for
development, but cannot produce a release verdict.

The command must pin both `--expected-branch` and the full
`--expected-head`. A release run uses a cold configure/build, `--broad`, the
default one million property cases, and `--external`. Use
`--require-external` only when every required external hook is genuinely
configured.

## Provenance

The report must record the full SHA, branch, remote URLs, clean status,
submodule state, host OS/CPU/RAM/disk, build configuration, tool versions, and
SHA-256 hashes of the tested LLVM binaries. The combined wrapper must also
verify the exact compiler-matrix dimensions, row order, schema, summary paths,
and every retained object, log, and disassembly artifact.

A source, dependency, emulator, firmware, or configuration change requires a
new report from a new immutable candidate.

## Required in-tree gates

Build LLVM, Clang, LLD, MC, object inspection, archive tools, and tests with
LLVM assertions enabled. Required gates are:

- all `llvm/test/CodeGen/X86/ia16` tests;
- every IA-16 MC and object-format test;
- all IA-16 Clang driver, preprocessor, Sema, and CodeGen tests;
- IA-16 LLD, archive, `llvm-objcopy`, and `llvm-readobj` tests;
- broad X86 CodeGen and MC before release acceptance;
- the segmented-memory property model at its default one million cases;
- the complete retained compiler matrix;
- all IA-16 acceptance-harness unit tests;
- `git diff --check` and a clean worktree.

A crash, assertion, verifier error, silent timeout, unexplained XFAIL, forged or
missing artifact, or silently narrowed relocation is a failure.

## Compiler matrix

Exercise exactly:

| Dimension | Values |
|---|---|
| CPU floor | 8086, 80186, 80286, 80386 in 16-bit mode |
| Memory model | tiny, small, medium, compact, large |
| Optimization | `-O0`, `-O1`, `-O2`, `-O3`, `-Os`, `-Oz` |
| Debug | none, line tables, full debug information |
| Object format | ELF, OMF |
| Floating point | default implemented mode, soft-float |

This is 2,880 retained cells. Every row must identify its exact CPU, model,
optimization, debug level, object format, and floating-point mode and must
retain a non-empty object, compile log, and disassembly with verified sizes and
SHA-256 hashes.

Across the corpus verify 8-, 16-, 32-, and 64-bit signed and unsigned integer
operations; data/function pointer sizes and address spaces; direct and indirect
near/far calls; returns; varargs; structure passing; interrupt and all
implemented calling conventions; large/dynamic stack frames; spills; switch
lowering; inline assembly constraints; fixed/global registers; and compiler-rt
helper resolution.

The assembler must reject instructions above the selected CPU floor. In
particular, an 8086 selection must reject immediate `push`, `enter`, `leave`,
`pusha`, immediate three-operand `imul`, and 80386-only 0F-map instructions.

## Segmented pointers and memory

Test near, far, and huge nulls; casts; integer round trips; equivalent physical
aliases; arithmetic; comparisons; subtraction; static initializers; function
pointers; pointers in aggregates; boundary crossing; and foreign-produced
pointer values.

Test `memcpy`, `memcpy.inline`, `memmove`, `memset`, and `memset.inline` for
same- and cross-address-space operands, zero and 64 KiB lengths, volatile
operations, forward/backward overlap, segment aliases, 64 KiB boundary
crossing, and one-megabyte wrap.

Segmented atomics are currently an intentional unsupported case. They must fail
with the stable documented diagnostic. A crash, hang, or non-atomic lowering is
a failure.

## Object and linker gates

Use independent producers and consumers. Inspect relocations, records, linker
maps, and final bytes, not merely exit status. Cover ELF and OMF
public/external symbols, near/far calls, offset/segment pairs, genuine 32-bit
fields, common/BSS, groups, COMDAT/communal data, weak/alias records where
supported, index growth, FIXUPP splitting, exact 64 KiB BSS, large initialized
segments, archives, and mixed-producer libraries.

## Executable and runtime gates

Produce and execute:

- a 512-byte MBR/boot sector with `55 aa` and a deterministic marker;
- a BIOS option ROM with size byte, zero checksum, valid entry, and marker;
- a DOS `.COM` program;
- DOS MZ executables in every applicable model;
- mixed LLVM/Watcom and LLVM/MASM-family executables;
- a multi-segment application;
- near/far function-pointer and huge-pointer boundary probes; and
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
required failure is `REJECT`; broken provenance, a moving candidate ref, a
dirty checkout, or incomplete combined-wrapper execution is `INVALID RUN`.
