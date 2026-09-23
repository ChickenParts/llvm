# Mach-O architecture-completeness plan

Status: cross-architecture design roadmap

Mach-O support in this fork is not limited to the architectures currently used
by modern Apple operating systems. The long-term goal is a complete,
well-factored Mach-O path across every architecture for which a defensible CPU
type, relocation model, and test oracle can be established.

The first new end-to-end client is NeXTSTEP/OPENSTEP on M68K, but the work must
land as reusable MC, object, linker, binary-utility, debugger, and test
infrastructure rather than as a one-off NeXT linker.

## Decisions

1. **Mach-O is an object format, not a synonym for Darwin.** A triple may
   select Mach-O for NeXTSTEP, OPENSTEP, historical Darwin, an emulator test
   environment, or another documented Mach-derived platform.
2. **Complete the historical matrix before inventing replacements.** Every
   architecture with surviving Mach-O relocation definitions and a usable CPU
   backend is a full object-and-link target. CPU types present only in surviving
   machine headers receive parser, dumper, archive, and fat-binary support first
   while their relocation history is researched.
3. **M68K is the first new architecture.** It is immediately useful for
   NeXTSTEP, exercises 32-bit big-endian Mach-O, and exposes assumptions hidden
   by the modern little-endian architecture set.
4. **Architecture support is registered, not scattered through switches.** MC,
   LLD Mach-O, object readers, `llvm-lipo`, and LLDB should share canonical CPU
   type/subtype and relocation-policy descriptions where their abstractions
   overlap.
5. **Static linking is the first gate, not the finish line.** A platform is not
   complete until native objects, archives, executables, shared libraries,
   dynamic relocations, debug information, and the platform ABI are validated.
6. **Universal binaries are architecture-agnostic.** Fat containers, archive
   selection, inspection, extraction, and replacement must work for arbitrary
   known CPU types, including big-endian and historical ones.
7. **Do not fabricate compatibility.** Unsupported relocations, ambiguous CPU
   subtypes, unknown pair records, overflow, and lossy conversions are errors.
   Recognition-only support must be labeled as such.
8. **OS and ABI policy stays above the format layer.** NeXT Objective-C,
   Darwin load commands, page sizes, deployment versions, startup, and dynamic
   loader conventions are platform profiles over a common Mach-O foundation.
9. **NeXT validation uses our QEMU implementation.** The primary executable,
   loader, debugger, and hardware oracle is `blanham/qemu-NeXT`, branch
   `metachicken`. It is part of the development system, not an optional external
   emulator recommendation.
10. **Compiler and emulator failures are separated by evidence.** Golden-object
    parsing, independent historical tools, loader traces, QEMU qtests, QMP,
    guest-visible diagnostics, and real hardware where available must identify
    whether a failure belongs to LLVM, the guest ABI, or QEMU. Neither project
    receives compatibility hacks that merely hide a defect in the other.

## Scope

The program covers:

* Clang target and driver selection;
* LLVM MC object emission;
* Mach-O object parsing and writing;
* architecture-specific relocations and fixups;
* LLD Mach-O static and dynamic linking;
* archives, ranlib tables, and architecture selection;
* thin and universal/fat binaries;
* `llvm-readobj`, `llvm-objdump`, `llvm-nm`, `llvm-size`, `llvm-ar`,
  `llvm-ranlib`, `llvm-lipo`, `llvm-strip`, and related utilities;
* DWARF, stabs where required, unwind metadata, and symbolication;
* LLDB object, register, breakpoint, unwind, and remote-debug support;
* deterministic golden-object and negative-format tests;
* platform sysroots, startup, libc/system boundaries, Objective-C runtimes,
  and emulator acceptance programs after the object path is proven;
* a reproducible QEMU-based NeXT validation harness.

The program does not require every historical CPU type to acquire an LLVM code
generator immediately. Parsing, preserving, inspecting, archiving, and slicing
an existing Mach-O file is a useful and independently testable capability.

## NeXT validation environment

The NeXT client is validated in the existing QEMU fork:

```text
repository: blanham/qemu-NeXT
branch:     metachicken
machines:   next-cube, next-station, next-station-color
```

That implementation already boots unmodified NeXTSTEP to a usable Workspace
Manager desktop and has dedicated NeXT machine, framebuffer, keyboard, optical,
and color-video qtests. LLVM integration should build on those capabilities.

The LLVM-side harness should be able to:

* create a clean M68K Mach-O fixture or executable;
* construct or update a disposable guest filesystem without mutating archival
  source images;
* launch a named QEMU machine and ROM/disk profile;
* capture serial, display-independent boot markers, guest exit status, QMP
  events, and QEMU logs;
* attach LLDB through QEMU's gdbstub or another explicitly implemented remote
  endpoint;
* distinguish loader rejection, relocation failure, guest crash, and emulator
  device failure;
* archive the exact LLVM commit, QEMU commit, ROM identity, disk identity,
  command line, and expected result;
* run a small smoke set in CI and a larger authenticated lab matrix separately.

The QEMU repository owns machine and device fidelity. LLVM owns object,
relocation, linker, runtime, and debugger correctness. Cross-repository issues
must include a minimal artifact and enough evidence to reproduce the boundary.

## Architecture matrix

### Rooster consumers and compiler-backend priorities

This Mach-O matrix is not the complete compiler architecture backlog. VAX is
promoted to a full compiler target because it is a current Rooster target;
recognizing historical VAX Mach-O headers alone does not satisfy that need.
Alpha is also a current Rooster target. Itanium (IA-64) is planned in Rooster.
These consumer priorities do not imply that Rooster requires Mach-O: initial
object formats, ABI, runtime, and linker requirements must follow the actual
consumer build and loader.

As of 2026-09-23, this fork has an experimental VAX backend with native
Rooster-to-Chick automatic boot acceptance; see `VAXBackendStatus.md` and #44.
Alpha, IA-64, SuperH, and OpenRISC remain missing here.
The recorded Rooster roadmap lists VAX, Alpha, HPPA, and SuperH as
bootstrapped, and IA-64 and OpenRISC as planned; HPPA is also missing here.
Existing Rooster support is an acceptance client, not evidence of LLVM support.
See Rooster's [architecture documentation](https://github.com/ChickenParts/Rooster/blob/metachicken/docs/architectures/README.md)
and [platform matrix](https://github.com/ChickenParts/Rooster).

VAX acceptance must include compiler and ABI tests, native object emission and
linking for the consumer, and a pinned Rooster boot/kernel-handoff test under
SIMH with positive and deliberately failing controls. Mach-O emission remains
a separate gate requiring the relocation and independent-tool evidence below.

Z80, Intel 8080, SM83, and MOS 6502 are also absent from this fork's backends.
They are candidates for a separate 8-bit roadmap, not implicit Mach-O clients.
The external [LLVM-Z80](https://github.com/llvm-z80/llvm-z80) project advertises
experimental Z80 and SM83 support; [LLVM-MOS](https://github.com/llvm-mos/llvm-mos)
provides a 6502-family backend and SDK ecosystem. Evaluate pinned source and
tests before choosing an integration plan. Neither Z80 nor SM83 support proves
8080 instruction legality or ABI support.

### Full object-and-link matrix

These families have surviving architecture-specific Mach-O material in the
cctools lineage and should receive complete support whenever the corresponding
LLVM backend is available:

| Family | CPU forms | Initial platform or test client | Priority |
| --- | --- | --- | --- |
| x86 | i386, x86_64, x86_64h | Darwin and OPENSTEP compatibility | Retain and audit |
| ARM | ARM32, ARM64, ARM64_32, arm64e subtypes | Darwin family | Retain and audit |
| PowerPC | PPC, PPC64 and historical subtypes | classic Darwin/Rhapsody | Restore and complete |
| M68K | generic MC680x0, 68030-only, 68040 | NeXTSTEP/OPENSTEP in qemu-NeXT | First new architecture |
| M88K | MC88000 family | Mach/experimental platform profiles | After backend readiness |
| i860 | big-endian i860 family | NeXT/Mach historical validation | After backend readiness |
| HPPA | PA-RISC 7100/7100LC family | OPENSTEP/NeXT port validation | After backend readiness |
| SPARC | 32-bit SPARC family | OPENSTEP/NeXT port validation | After backend readiness |

“Retain and audit” does not presume every historical 32-bit mode is currently
complete in every LLVM component. The first tranche records the actual state
of MC, LLD, utilities, and LLDB instead of treating successful modern Darwin
builds as proof of the whole family.

### Historical CPU-type recognition matrix

Surviving Mach machine headers also assign CPU types that do not all have a
surviving cctools relocation directory or a current LLVM backend. These types
must at minimum be recognized and preserved by readers, dumpers, archives, and
fat-binary tools:

* VAX (Mach-O recognition baseline; full compiler target promoted above);
* IBM ROMP;
* NS32032, NS32332, and NS32532;
* MIPS;
* little-endian i860;
* RS/6000;
* the historical MC98000 name sharing the value later used by PowerPC;
* VEO;
* `CPU_TYPE_ANY` and subtype-selection records where legal in containers.

A type graduates to full emission and linking only after we have:

1. an LLVM backend or a separately approved backend plan;
2. a documented Mach-O relocation encoding and endianness;
3. real object files or tool sources as an oracle;
4. a nontrivial round-trip and link test;
5. a platform, emulator, or loader that can validate the result when one
   existed historically.

### New architectures in this fork

The generic design must not make Mach-O impossible for other LLVM targets.
However, new CPU type numbers and relocation dialects are protocol decisions,
not local enum conveniences. An experimental architecture needs a checked-in
specification, collision audit, reader/writer tests, and a clear distinction
between private experimental IDs and historically assigned IDs.

No existing CPU type is to be repurposed merely because its original hardware
is obscure.

## Required generic architecture interface

The implementation should converge on an architecture descriptor or handler
used by the relevant layers rather than parallel ad-hoc switches. The exact C++
shape may differ by subsystem, but the shared facts include:

* Mach CPU type and valid subtype set;
* 32-bit, 64-bit, or 64_32 class;
* byte order;
* pointer and relocation field widths;
* minimum instruction and section alignment;
* default segment/page alignment by platform profile;
* relocation names, widths, signedness, PC-relative behavior, and extern/local
  interpretation;
* paired, scattered, section-difference, branch, GOT, stub, pointer, and
  dynamic-relocation semantics;
* branch ranges and relaxation opportunities;
* symbol-stub, lazy-binding, non-lazy-pointer, and GOT policy;
* unwind/debug register numbering and compact-unwind availability;
* archive and fat-binary CPU matching rules;
* canonical diagnostics and dumper formatting.

The MC target remains responsible for translating target fixups into Mach-O
relocations. The object library owns lossless parsing and serialization. LLD
owns link-time resolution, synthetic sections, relaxation, stubs, and dynamic
loader policy. Common tables should describe facts, not collapse these
responsibilities into one monolith.

## Endianness and width requirements

Big-endian support is a first-order requirement, not a byte-swap added after
M68K happens to work. Tests must cover:

* big- and little-endian 32-bit headers;
* big- and little-endian relocation records;
* 64-bit and 64_32 headers where defined;
* mixed-architecture fat files whose slices have different endianness;
* archive symbol tables containing big-endian objects;
* host-independent writing on both little- and big-endian build hosts;
* malformed swapped headers and intentionally inconsistent CPU metadata.

Writers must never serialize host-layout C structures directly.

## Triple and driver policy

`Triple::ObjectFormatType::MachO` must be independently selectable from the OS
name. Useful canonical clients include:

```text
m68k-next-nextstep
m68k-next-openstep
m88k-next-nextstep
hppa-next-openstep
sparc-next-openstep
i860-next-nextstep
powerpc-apple-darwin
```

The exact accepted spellings require a separate triple audit, especially where
historical vendor names conflict with modern conventions. The important rule is
that target backends inspect `getObjectFormat()` rather than assuming ELF from
the architecture or Mach-O from an Apple/Darwin OS name.

Driver logic separately selects:

* target ABI and calling convention;
* platform load-command/version policy;
* sysroot and startup objects;
* static or dynamic linker mode;
* Objective-C runtime;
* default CPU subtype;
* deployment and compatibility profile.

## LLVM MC work

For each full architecture:

1. make the assembler backend select an ELF or Mach-O object writer from the
   triple rather than hard-wiring one format;
2. define an `MCMachObjectTargetWriter` with CPU type/subtype and relocation
   translation;
3. audit fixup application so unresolved values are not prematurely written or
   truncated;
4. support section attributes, symbol descriptors, common/tentative symbols,
   weak definitions/references, subsections, indirect symbols, and assembler
   directives used by the platform tools;
5. add `llvm-mc` assemble/disassemble/round-trip tests against independent
   golden objects;
6. verify that generated code uses only relocations the writer and linker can
   represent.

M68K must not be implemented by translating a completed ELF object into Mach-O.
The native object writer is part of the acceptance gate.

## LLD Mach-O work

LLD should gain an architecture registry whose handlers provide relocation and
synthetic-section policy. Each architecture progresses through:

### Static gate

* relocatable object input;
* archives and symbol-table selection;
* section and symbol layout;
* absolute, PC-relative, section-difference, and architecture-specific pairs;
* executable and relocatable output;
* dead stripping and subsection behavior;
* deterministic map and diagnostics;
* link against historical static libraries where licensing permits tests.

### Dynamic gate

* dylib/stub input;
* symbol interposition and weak/coalesced definitions;
* GOT/non-lazy pointers;
* stubs and lazy pointers where the platform uses them;
* rebasing, binding, and relocation metadata appropriate to the historical
  loader rather than automatically imposing the newest dyld format;
* two-level or flat namespaces as selected by the platform;
* bundle/module output;
* loader-compatible install names, dependencies, and entry points.

NeXT and early Darwin profiles may require load commands and dynamic-linker
metadata that differ materially from contemporary macOS. Those are explicit
profiles, not compatibility hacks hidden in the M68K relocation handler.

## Binary utilities and fat files

The utility gate is deliberately early because it creates the inspection and
fixture tools needed by later work:

* losslessly parse and print every known CPU type and subtype;
* create, list, verify, extract, replace, and thin arbitrary fat slices;
* preserve unknown-but-well-formed slices during unrelated edits;
* reject duplicate or overlapping slices and alignment overflow;
* inspect relocation records without requiring a code generator;
* read and write archives containing any supported Mach-O architecture;
* permit explicit architecture names and numeric CPU type/subtype forms;
* never silently map an unknown historical type to the host architecture.

`llvm-lipo` becomes the primary architecture-matrix smoke tool rather than an
Apple-modern-architecture special case.

## Debugging and Objective-C

Object emission alone is insufficient for the NeXT client. M68K and later
historical architectures need:

* DWARF and, where required for compatibility, stabs ingestion;
* Mach-O symbol and section discovery in LLDB;
* architecture register contexts;
* software breakpoints and stepping;
* frame-chain and DWARF unwinding;
* Objective-C runtime discovery, class/method metadata, and exception frames;
* remote protocol tests against `blanham/qemu-NeXT` on `metachicken`;
* deterministic LLDB scripts that can be run against both a smoke guest and the
  authenticated lab images.

Objective-C metadata belongs to the platform/runtime ABI. The Mach-O layer must
preserve arbitrary sections and relocations without embedding one era’s
Objective-C assumptions into the generic writer.

## Golden corpus and provenance

Before implementing a historical writer, collect the smallest legally usable
corpus of independently produced fixtures:

* one empty/minimal object;
* local and external symbol references;
* each relocation type and legal pair;
* common, weak, indirect, and section-difference symbols;
* archive member and ranlib table;
* static executable;
* shared library and client where applicable;
* fat container containing the architecture;
* debug-information object;
* intentionally malformed variants for every boundary check.

For each fixture record tool name/version, source or generation recipe,
license/provenance, byte order, CPU subtype, and expected semantic dump. Tests
should compare parsed meaning first and exact bytes where deterministic output
is part of the format contract.

## Implementation tranches

### Tranche 0: audit and corpus

* inventory current LLVM MC, LLD, utility, and LLDB support per architecture;
* inventory cctools relocation headers and linker code;
* collect golden objects and document gaps;
* add one machine-readable architecture/status manifest;
* pin a known-good `qemu-NeXT` commit and define the reproducible guest corpus.

### Tranche 1: generic object and utility foundation

* remove little-endian and modern-CPU assumptions from generic Mach-O code;
* complete CPU type/subtype parsing and display;
* make fat and archive tools architecture-agnostic;
* add cross-endian malformed-input tests;
* define the architecture-handler contract.

### Tranche 2: M68K native objects and static links

* M68K MC Mach-O writer;
* complete M68K relocation reader/writer;
* M68K static and relocatable LLD links;
* archives, symbols, DWARF/stabs, and deterministic dumps;
* minimal NeXTSTEP static CLI executable under `qemu-NeXT`;
* automated loader result capture through QMP, serial/guest markers, or the
  smallest reliable guest-side reporting path.

### Tranche 3: NeXT dynamic and Objective-C path

* M68K shared libraries and dynamic loader metadata;
* NeXT startup, system ABI, and sysroot;
* Objective-C runtime compatibility;
* Foundation/AppKit acceptance programs;
* LLDB remote debugging against QEMU;
* a GUI smoke test that reaches and exits Workspace Manager cleanly.

### Tranche 4: restore legacy Apple families

* audit and complete PPC/PPC64;
* audit i386 and ARM32 across MC, LLD, tools, and LLDB;
* preserve modern x86_64, ARM64, ARM64_32, and arm64e regressions;
* validate mixed old/new universal binaries.

### Tranche 5: other historical full-matrix architectures

Bring up M88K, i860, HPPA, and SPARC as their LLVM backends become ready:

1. object reader and golden dumps;
2. MC writer;
3. static linker;
4. archive/fat/debug support;
5. platform runtime or freestanding loader test;
6. dynamic linking where a historical client and loader exist.

### Tranche 6: recognition-only CPU types

* complete lossless parser/fat/archive handling;
* research missing relocation specifications;
* promote ROMP, NS32K, MIPS, little-endian i860, RS/6000, or VEO to Mach-O
  emission and linking only when their graduation evidence is present;
* collect VAX's Mach-O graduation evidence alongside its separately promoted
  Rooster compiler target; do not block consumer code generation on Mach-O.

## Acceptance criteria

A full architecture is complete only when all of the following pass:

1. `llvm-mc` emits a native Mach-O object and independent tools accept it.
2. LLVM tools losslessly inspect independent historical objects.
3. Relocation tests cover every supported type, pair, overflow, and rejection
   path.
4. `ld64.lld` produces a runnable static executable.
5. Archives and fat binaries select the correct subtype and preserve all other
   slices.
6. Debug information resolves source, symbols, registers, and stack frames.
7. The platform acceptance program runs under its named loader/emulator or on
   hardware; the NeXT M68K gate specifically runs in `blanham/qemu-NeXT`.
8. Dynamic platforms load a shared library built by the new toolchain.
9. Existing modern Darwin architecture tests remain green.
10. No architecture support depends on translating through ELF for its native
    object path.
11. Every QEMU-dependent acceptance result records the exact QEMU commit and
    guest-image identities.
12. A failure can be reproduced independently enough to assign it to LLVM,
    QEMU, or the guest/runtime layer without speculative workarounds.

## Relationship to the 68K platform roadmap

The M68K/NeXT work is the first proving client of this plan. Classic Macintosh,
AmigaOS, Atari TOS, Palm OS, TI-OS, and Human68k may continue to use ELF as a
private staging format because their native delivery formats are not Mach-O.
That does not reduce the priority of native M68K Mach-O: it is a separate,
cross-architecture object-format program whose reusable results also benefit
PPC, M88K, i860, HPPA, SPARC, and the binary utilities as a whole.
