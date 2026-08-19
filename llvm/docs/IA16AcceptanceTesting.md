# IA-16 testing and acceptance

This document defines the release-gate process for the LLVM IA-16 target. It is
intended to distinguish a compiler that can emit a few demonstrations from a
toolchain that can reliably produce BIOS option ROMs, boot sectors, DOS
programs, mixed Open Watcom/MASM objects, and segmented-memory applications.

Acceptance is performed against one immutable Git commit. Do not edit source,
regenerate checked-in files, or change compiler flags while a run is in
progress. Start a new report for every code, dependency, emulator, firmware, or
configuration change.

## Automated in-tree runner

From a clean checkout of the acceptance candidate:

```sh
HEAD=$(git rev-parse HEAD)
python3 llvm/utils/ia16/run-acceptance.py \
  --configure \
  --broad \
  --expected-branch agent/ia16-acceptance-candidate \
  --expected-head "$HEAD"
```

The runner records:

- exact Git branch, commit, status, and submodule state;
- host compiler, CMake, Ninja, Python, and platform versions;
- commands, return codes, durations, and separate logs for every gate;
- SHA-256 hashes of the tested LLVM tools;
- one million deterministic randomized segmented-`memmove` cases by default;
- focused IA-16 LLVM, MC, object, Clang, linker, and archive tests;
- optional broad X86 CodeGen and MC regression suites;
- one command hook for each foreign linker, emulator, and hardware gate;
- a JSON manifest, Markdown summary, compressed report archive, and archive
  SHA-256.

A configured external hook is a required gate. An unset hook is reported as
skipped unless `--require-external` is supplied.

## External hook contract

Each hook is a shell command supplied through an environment variable:

```text
IA16_WATCOM_TEST_CMD
IA16_JWLINK_TEST_CMD
IA16_MASM_TEST_CMD
IA16_GNU_BINUTILS_TEST_CMD
IA16_DOSBOX_TEST_CMD
IA16_QEMU_TEST_CMD
IA16_86BOX_TEST_CMD
IA16_REAL_HW_TEST_CMD
```

The runner exports these variables to every command:

```text
IA16_ACCEPTANCE_SOURCE_DIR
IA16_ACCEPTANCE_BUILD_DIR
IA16_ACCEPTANCE_REPORT_DIR
IA16_ACCEPTANCE_GIT_HEAD
```

An external command must return zero only when its complete assigned matrix
passes. It must copy generated binaries, linker maps, emulator logs, serial
captures, screenshots where useful, and a machine-readable result file into
`$IA16_ACCEPTANCE_REPORT_DIR`.

## Required acceptance phases

### 1. Build and compiler regressions

Build LLVM, Clang, LLD, MC, object utilities, and archive tools with assertions
enabled. Required tests are:

- the complete `llvm/test/CodeGen/X86/ia16` directory;
- every IA-16 MC and object test;
- all IA-16 Clang driver, preprocessor, Sema, and CodeGen tests;
- every IA-16-specific LLD, archive, `llvm-objcopy`, and `llvm-readobj` test;
- the broad X86 CodeGen and MC suites before release acceptance.

No crash, verifier error, assertion, silent test timeout, or unexplained XFAIL
is acceptable.

### 2. CPU and memory-model matrix

Exercise every implemented CPU floor and memory model independently:

| Dimension | Required values |
|---|---|
| CPU | 8086, 80186, 80286, 80386 in 16-bit mode |
| Memory model | tiny, small, medium, compact, large |
| Optimization | `-O0`, `-O1`, `-O2`, `-Os`, `-Oz` |
| Debug | none, line tables, full debug information |
| Arithmetic | 8-, 16-, 32-, and 64-bit signed/unsigned integer operations |
| Floating point | soft-float helpers and each implemented 8087/287/387 path |

For every memory model verify data-pointer size, function-pointer size, default
data and code address spaces, near/far calls, indirect calls, returns, varargs,
structure passing, and symbol decoration. A model must fail with a stable
front-end diagnostic rather than silently falling back to another model when a
feature is unsupported.

### 3. Segmented-pointer semantics

Required runtime probes include:

- near, far, and huge null pointers;
- casts among near, far, huge, and integer representations;
- equality of different segment:offset aliases of the same physical address;
- huge-pointer addition, subtraction, ordering, and normalization;
- dereferences on both sides of a 64 KiB boundary;
- physical-address wrap behavior at one megabyte where the selected execution
  environment permits it;
- arrays, structures, unions, packed records, and function pointers containing
  segmented pointers;
- `memcpy`, `memmove`, and `memset` for same- and cross-address-space operands,
  including overlap, aliases, volatile operations, zero length, 64 KiB length,
  and boundary crossing.

Segmented atomics are currently an intentional unsupported case. The compiler
must issue the documented diagnostic; a crash, hang, or silently non-atomic
lowering is a failure.

### 4. Object and linker interoperability

Build equivalent producers and consumers around a shared set of source and
assembly fixtures. Preserve the producer identity of every object in the
report.

Required combinations, where the relevant tool supports the format, include:

- LLVM ELF objects consumed by LLD and GNU IA-16 tools;
- LLVM OMF objects consumed by Open Watcom WLINK;
- LLVM OMF objects consumed by JWlink;
- LLVM OMF objects consumed by Microsoft LINK-era tooling;
- Open Watcom C and WASM objects linked with LLVM-produced objects;
- MASM-produced objects linked with LLVM-produced objects;
- mixed static libraries with producer order permuted;
- objects copied, stripped, archived, extracted, and re-linked with LLVM object
  utilities and at least one foreign implementation.

Inspect relocations and final bytes, not merely linker exit status. Cover at
least offset, segment, far-pointer, near/far call, PC-relative, and genuine
four-byte fields. A four-byte request must never be silently represented by a
16-bit relocation. Verify OMF record lengths, checksums, index growth beyond
127, FIXUPP splitting, segment limits, communal/BSS data, public/external
symbols, groups, and segment-class names.

### 5. Executable-format gates

Produce and execute all applicable formats:

| Format | Structural checks | Execution checks |
|---|---|---|
| MBR / boot sector | exactly 512 bytes, `55 aa`, valid entry layout | boots, prints marker, reads disk, returns or halts intentionally |
| BIOS option ROM | `55 aa`, size units, checksum zero, valid init entry | discovered by BIOS, initializes once, leaves machine usable |
| DOS `.COM` | valid origin and single-segment assumptions | PSP access, command tail, file I/O, exit code |
| DOS MZ `.EXE` | header, relocation table, segment sizes, entry/stack | relocation, far calls, heap/stack, file I/O, exit code |
| DOS extender | correct stub and protected-mode payload | startup, DPMI services, exception/exit path |

Each image must contain a unique build marker and machine-readable pass/fail
record so stale output cannot be mistaken for the current candidate.

### 6. Emulator and hardware matrix

Use at least:

- DOSBox-X for DOS `.COM`, MZ, and extender behavior;
- QEMU for boot sectors, option ROMs, and firmware integration;
- 86Box for CPU- and chipset-faithful 8086/286/386 behavior;
- real hardware for the final boot-sector, option-ROM, and DOS smoke gates.

Record emulator version, machine definition, BIOS hash, CPU type, memory size,
disk-image hash, command line or configuration file, serial output, exit code,
and any screenshot used as evidence. Repeat failures from a fresh process and a
fresh copy of the image before classifying them as compiler defects.

## Current candidate blockers that acceptance must not hide

The acceptance candidate intentionally exposes several remaining backend
boundaries:

1. The audited base still contains an IA-16 byte-register-class fallback that
   can widen impossible byte subregister requests, plus a target-wide
   `MachineCSE` disable used as a workaround. This must be fixed and the pass
   re-enabled before release acceptance.
2. The audited ELF writer still requires a complete review of generic
   four-byte relocations. Any path that maps a four-byte request to a 16-bit
   relocation is a release blocker.
3. Arbitrary typed AS4 huge-pointer arithmetic and dereference lowering is not
   yet complete on the audited base. The segmented-memory intrinsic expansion
   does not by itself satisfy the full huge-pointer gate.
4. Segmented atomic operations are rejected deliberately rather than
   implemented. This is acceptable only as a documented unsupported feature,
   not as full matrix support.
5. Foreign linker, executable-image, emulator, and hardware gates have not been
   completed merely because LLVM can read back its own object files.

## Result classification

Use one of these classifications for every non-pass result:

- `COMPILER-CODEGEN`: invalid machine code, verifier failure, crash, or ABI bug;
- `COMPILER-FRONTEND`: wrong type, address space, calling convention, or
  diagnostic;
- `OBJECT-WRITER`: malformed record, relocation, symbol, or section;
- `LINKER`: incorrect resolution, relocation, layout, library, or output image;
- `RUNTIME`: helper, startup, ABI, memory-model, or library defect;
- `EMULATOR`: reproducible emulator-only divergence;
- `ENVIRONMENT`: missing dependency, host failure, permissions, or bad setup;
- `HARNESS`: test or evidence-collection defect;
- `DOCUMENTED-UNSUPPORTED`: stable intentional rejection with a matching test.

Do not combine unrelated failures under one result. Record the earliest phase
that diverges, the minimal reproducer, exact command, expected and actual
bytes/behavior, exit status, tool versions, and hashes of every input and
output artifact.

## Acceptance decision

A candidate is ready for merge only when:

- every required in-tree gate passes on a clean exact commit;
- every required foreign-tool and executable-format gate passes;
- no required emulator or hardware gate is skipped;
- all known silent-miscompile and silent-truncation paths are closed;
- all remaining unsupported behavior is deliberate, diagnosed, documented,
  and tested;
- the complete report archive and SHA-256 are preserved.
