# Motorola 68k platform inventory

Status: planning and prioritization ledger

This file records the wider Motorola 68000-family platform surface so work on
Macintosh, Amiga, and Atari does not accidentally define the whole project by
the first three targets. It distinguishes targets that need genuinely native
container/API work from systems that can mostly reuse an ordinary ELF, a.out,
or COFF toolchain.

Mach-O is no longer treated as merely one platform entry in this ledger. Native
Mach-O support across the complete historical architecture matrix is a separate
cross-architecture LLVM program described in the
[Mach-O architecture-completeness plan](../../docs/MachOArchitectureMatrix.md).
NeXTSTEP/OPENSTEP on M68K is its first new end-to-end platform client.

The priority labels are architectural, not a promise to implement every target
strictly in sequence. A platform moves into active work only when it has a named
branch, acceptance program, and available test oracle.

## Selection rules

A platform merits a first-class hosted target when several of these are true:

* it had a substantial native application ecosystem;
* users expect a native executable, resource, package, or module rather than a
  flat binary;
* operating-system entry uses a non-C ABI such as traps, vectors, parameter
  blocks, ROM tables, or special global-pointer state;
* source compatibility requires generated native headers or an SDK importer;
* segmented code, relocatable resources, callbacks, or dynamic loading affect
  compiler code generation;
* independent emulators, loaders, SDKs, or surviving hardware can validate the
  result.

A machine can still deserve excellent LLVM support without becoming a new
object format. Raw-ROM machines should usually be platform profiles over the
normal M68k ELF backend. Unix and RTOS systems using known object families
should normally be triples, driver/sysroot work, ABI tests, and legacy-format
readers rather than new packaging architectures.

Language accessibility and source preservation are also real scheduling
constraints. A target whose authoritative SDK and ABI material is not yet
available in a language the implementation agents can reliably audit remains a
first-class target, but its compiler work waits behind a separate documentation
and translation project rather than embedding bulk translation into LLVM.

## Priority overview

| Tier | Platform family | Native delivery boundary | Work class |
| --- | --- | --- | --- |
| Active | Classic Macintosh | `CODE` resources/resource fork | Native packager plus trap/API catalog |
| Active | AmigaOS | HUNK load file | Native packager plus library-vector catalog |
| Active | Atari TOS/GEM | `.PRG`/`.TOS`/`.TTP` | Native packager plus trap/parameter-block catalog |
| Cross-architecture foundation | Complete historical Mach-O matrix | Objects, archives, executables, dylibs, fat files | MC, LLD, tools, LLDB, and per-architecture relocations |
| Next hosted | Palm OS 68K | PRC/PDB resource database | Native packager, segmented code, system-trap catalog |
| Next hosted | NeXTSTEP/OPENSTEP 68K | Native Mach-O | First proving client of the all-architecture Mach-O program |
| Next hosted | TI-89/TI-92 Plus/Voyage 200 | TI variable/program formats | Native packager plus ROM-vector catalog |
| First-class, translation-gated | Sharp X68000/Human68k | `.X` executable | Native packager plus DOS/IOCS catalog after separate documentation work |
| Serious second wave | OS-9/68K and CD-i | OS-9 module | Native module writer plus system-call catalog |
| Serious second wave | Sinclair QL QDOS/SMSQ/E | QDOS executable header over legacy objects | Thin packager plus trap/sysroot work |
| ROM profile | Sega Mega Drive/Genesis and Mega-CD | Cartridge/CD program image | ELF link, startup, ROM packer, hardware/BIOS SDK |
| ROM profile | Neo Geo and selected arcade boards | Board-specific ROM set | ELF link plus multi-image/bank packer |
| Archive/long tail | CP/M-68K, Lisa, Magic Cap, and others | Various | Record now; investigate before scheduling |

## Active hosted targets

### Classic Macintosh

The active `m68k-apple-classic` work remains the reference implementation for
ELF staging, native packaging, declarative ABI facts, generated bridges, host
mocks, and emulator validation.

Later Macintosh profiles remain part of this family rather than separate
machine targets:

* multi-segment classic applications;
* drivers, INITs, definition procedures, HyperCard externals, and other
  executable resources;
* MPW object/library import;
* CFM-68K and PEF;
* A/UX compatibility layers where classic Toolbox interoperation is needed.

### AmigaOS

`m68k-commodore-amigaos` covers the hosted Amiga family: original AmigaOS,
CDTV/CD32 application profiles, accelerated 020-060 systems, and compatible
machines such as the DraCo. CPU, FPU, chipset, and OS-version selection are
profiles, not separate triples.

Native HUNK relocatable objects, libraries/devices, residents, overlays,
Workbench packaging, and A4 small-data are later profiles of the same target.

### Atari TOS/GEM

`m68k-atari-tos` covers ST, STE, TT, Falcon, compatible TOS systems, EmuTOS,
MagiC/Geneva/MultiTOS compatibility, and later FreeMiNT integration. Console,
GEM application, desk-accessory, TT/Falcon, and alternate-memory behavior are
output/sysroot profiles.

FreeMiNT ELF/a.out applications are the easy hosted lane; native TOS program
files and GEM trap mappings are the distinctive work.

## Cross-architecture Mach-O foundation

Mach-O support must be completed as a reusable LLVM-wide object-format program,
not implemented only inside the NeXT/M68K target.

The full-object matrix includes every family with surviving architecture
specific material in the cctools lineage when an LLVM backend is available:

* x86 and x86-64;
* ARM32, ARM64, ARM64_32, and architecture subtypes such as arm64e;
* PowerPC and PowerPC64;
* M68K;
* M88K;
* i860;
* HPPA;
* SPARC.

Historical CPU types that currently lack a complete relocation specification or
backend still receive lossless reader, dumper, archive, and universal-binary
support. That recognition lane includes VAX, ROMP, NS32K variants, MIPS,
little-endian i860, RS/6000, VEO, and other types established by surviving Mach
headers.

M68K/NeXT is first because it provides an immediate platform acceptance target
and forces generic code to handle 32-bit big-endian Mach-O. PowerPC/PPC64 and
legacy 32-bit Darwin families follow as restoration/audit work; M88K, i860,
HPPA, and SPARC proceed as their CPU backends become ready.

The authoritative architecture matrix, subsystem split, implementation
tranches, and acceptance gates live in
[`llvm/docs/MachOArchitectureMatrix.md`](../../docs/MachOArchitectureMatrix.md).

## Next hosted targets

### Palm OS 68K

**Decision: first-class target, and the clearest next sibling of classic Mac.**

The target is Palm OS 68K, not one specific Pilot model. It covers the 68K
application ABI and resource-database ecosystem across compatible Palm OS
hardware. Native ARM applications are a separate future target; 68K
compatibility on later devices belongs to the Palm 68K application profile.

Proposed spelling, subject to `Triple` review:

```text
m68k-palm-palmos
```

Distinctive requirements:

* PRC/PDB resource-database writing and inspection;
* application metadata, creator/type IDs, forms, menus, bitmaps, strings, and
  arbitrary resources;
* one or more `code` resources and cross-resource calls;
* system calls expressed through Palm system traps/call sequences;
* application globals through A5 and alternate A4 global-pointer models for
  libraries or special projects;
* entry-point and callback prologue/epilogue behavior;
* launch-code profiles that determine whether application globals exist;
* native shared libraries, hacks, stand-alone code resources, and database
  tools as later output profiles.

The existing Palm GCC tools are particularly useful as a semantic oracle: they
model system-trap call sequences, special entry-point attributes, code-resource
sections, A5/A4 globals, resource post-linking, and multi-resource support.
They should inform tests and importer design, not be copied into LLVM.

The shared API schema needs at least these future bridge concepts:

```text
system-trap
call-sequence
segmented-resource-call
entrypoint-global-context
```

The bootstrap should mirror the successful Mac architecture:

```text
Clang M68k -> ELF objects -> constrained ELF sidecar -> Palm PRC packager
```

First acceptance program:

1. build a native PRC with a form and event loop;
2. call a generated Palm OS API through a system-trap bridge;
3. use writable globals correctly;
4. include a generated resource;
5. launch under an independent Palm emulator and against host mocks.

### NeXTSTEP/OPENSTEP on 68K

**Decision: first-class workstation target and first new client of the
cross-architecture Mach-O program.**

Proposed spelling:

```text
m68k-next-nextstep
```

NeXT is the major omission hidden by the initial “not a.out/COFF/ELF” test. Its
native development ecosystem is Mach-O. Unlike HUNK, TOS, or PRC, the correct
result is native M68K Mach-O objects and links, not an ELF-only final packager.

Platform-specific work remains substantial even after the generic Mach-O
foundation exists:

* NeXT section, segment, executable, object, archive, and symbol conventions;
* static-link bootstrap followed by native shared libraries and dynamic-loader
  integration;
* NeXT M68K C ABI, startup, syscall/libSystem boundary, and sysroot;
* Objective-C runtime metadata and message-dispatch compatibility;
* Foundation/AppKit headers and import-library or stub generation using the
  clean-room semantic-catalog policy where practical;
* DWARF/stabs and debugger validation against historical tools and Previous.

The generic work owned by the Mach-O roadmap includes the M68K MC writer,
relocation mapping, LLD Mach-O architecture handler, big-endian object support,
archives, fat files, binary utilities, and LLDB object plumbing.

First acceptance program:

1. native static Mach-O CLI executable;
2. native shared-library call;
3. minimal Objective-C program using the system runtime;
4. simple AppKit window under Previous.

### TI-89, TI-92 Plus, and Voyage 200

**Decision: promote to the first-class hosted queue ahead of X68000.**

The TI 68K calculators had a serious native-code ecosystem, unusually complete
surviving GCC-era tooling, distinctive native containers, and a compact enough
platform surface to make a strong follow-on target.

Proposed spelling:

```text
m68k-ti-tios
```

Distinctive work:

* TI variable/transfer/program containers and calculator-model metadata;
* native startup variants and model/AMS-version gating;
* relocation, BSS, compression, and kernel/no-kernel output profiles;
* ROM jump-table calls and optional A-line/F-line call encodings;
* stack/register ABI attributes and callbacks;
* clean-room ROM-call catalog, generated bridges, and host mocks;
* linking and packaging that preserve the size constraints and model-specific
  launch rules of the calculator environment.

The historical TIGCC/GCC4TI stack is a strong oracle: it uses an OS jump table,
special stack-parameter attributes, model and OS-version profiles, optional
F-line calls, and a dedicated linker with TI-OS output formats.

The initial implementation should use the familiar staging architecture:

```text
Clang M68k -> ELF objects -> retained-relocation link -> TI program packager
```

First acceptance program:

1. produce a native calculator program/transfer object for one well-supported
   model profile;
2. call a generated ROM-vector API;
3. use writable BSS and callbacks correctly;
4. reject an incompatible calculator or AMS version deterministically;
5. run under an independent calculator emulator and against host mocks;
6. expand the same source to TI-89, TI-92 Plus, and Voyage 200 profiles.

### Sharp X68000 and Human68k

**Decision: first-class regional computer target, but gated behind a separate
Japanese documentation and translation project.**

The machine has a substantial software catalog, an active homebrew scene, a
distinctive executable, and two valuable native API families. The language
barrier is nevertheless a material correctness risk: compiler ABI work should
not proceed from partial machine translation of scattered references.

Proposed spelling:

```text
m68k-sharp-human68k
```

Distinctive requirements:

* Human68k `.X` executable writing and inspection;
* retained relocations, symbols, text/data/BSS, base-address profiles, and
  startup/command-tail handling;
* `.R` absolute files, `.Z` drivers, boot sectors, and resident programs later;
* Human68k DOS calls using their native call encoding and stack convention;
* IOCS register calls through trap 15;
* exact callback/register preservation and error conventions;
* clean-room DOS/IOCS headers, manifests, generated bridges, and host mocks;
* graphics, audio, input, and filesystem smoke programs.

A maintained GCC/newlib toolchain already proves the preferred architecture:
retain relocations in an M68k ELF link, convert the result to `.X`, provide a
native startup, and expose DOS and IOCS libraries. LLVM can use the same format
boundary while supplying stricter validation and generated ABI maps.

#### Translation-project dependency

Bulk translation is explicitly out of scope for this LLVM repository. A
separate preservation/translation project should produce:

* an inventory of manuals, SDKs, magazines, header sets, and tool sources;
* provenance and redistribution status for every source;
* faithful transcription before translation;
* a shared Japanese/English technical glossary;
* versioned bilingual documents with page/section correspondence;
* independently reviewed translations of ABI-critical passages;
* machine-readable DOS, IOCS, executable-format, structure-layout, and hardware
  catalogs with citations back to the originals;
* errata and disagreements rather than silently choosing one source.

LLVM may consume released English and structured artifacts from that project.
It should not own OCR, general translation, or historical-document editorial
work, and no auto-translated declaration should enter the checked-in ABI
catalog without technical review.

The target moves from translation-gated to active once the separate project has
produced enough reviewed material for an executable writer, startup, DOS-call
tranche, IOCS-call tranche, and independent acceptance test.

First acceptance program after that gate:

1. `.X` console application using a generated Human68k DOS call;
2. IOCS graphics/input demo using generated register bridges;
3. launch under XEiJ or another independent emulator;
4. retain an ELF/DWARF sidecar for GDB.

## Serious second-wave hosted targets

### OS-9/68K and Philips CD-i

OS-9 is the most important embedded/industrial custom-module target. CD-i gives
it a recognizable consumer profile, while the base OS target is useful beyond
one machine.

Proposed spelling:

```text
m68k-microware-os9
```

Likely work:

* strict OS-9 module header, extended header, parity, CRC, name, type/language,
  entry, memory, stack, initialized-data, and reference-list handling;
* program, trap-library, driver, file-manager, system, descriptor, and data
  module profiles;
* position-independent/reentrant code requirements;
* register/system-call bridge catalog and module startup;
* CD-RTOS/CD-i as a sysroot, hardware, multimedia, and disc-image profile.

The exact OS-9/68K and CD-RTOS revisions must be compared before claiming one
serializer covers all of them. Existing module parsers establish a concrete
32-bit big-endian M68k format with native module metadata and a trailing CRC,
but profile differences remain a research task.

### Sinclair QL QDOS and SMSQ/E

The QL is historically important enough to track, but much of its compiler
pipeline can remain a conventional M68k COFF/a.out/ELF staging path with a thin
native executable header and runtime.

Proposed spelling:

```text
m68k-sinclair-qdos
```

Distinctive work:

* QDOS/SMSQ/E executable header and job startup;
* register-based trap/API bridges;
* channels, jobs, memory, devices, extensions, and Pointer Environment
  interfaces;
* QL-specific structure layouts and string conventions;
* 68000 baseline plus later 020/040/060-compatible systems.

This should not require a new LLVM object format during bootstrap.

## First-class ROM and bare-metal profiles

These machines are mainstream 68K software targets, but they should not be
forced into the hosted-OS catalog architecture.

### Sega Mega Drive/Genesis

This is too important to omit from the overall LLVM 68K platform matrix. It is
also comparatively straightforward:

* ordinary M68k ELF objects and static link;
* vector table, reset/startup, RAM initialization, and memory map;
* cartridge header, region/product metadata, checksum, and padding;
* ROM/RAM section placement and optional bank/mapper profiles;
* VDP, PSG, YM2612, controller, DMA, and timing headers;
* emulator and hardware smoke tests.

Sega CD/Mega-CD adds a second 68000, disc layout, communication area, BIOS call
mapping, and sub-CPU program packaging. The 32X remains a Genesis-family
multi-architecture profile rather than a pure M68k target.

A target triple is optional. A normal `m68k-none-elf` toolchain plus an
installed `genesis` platform/sysroot and packer may be cleaner than encoding a
console in `Triple`.

### Neo Geo and arcade families

Neo Geo is the next useful ROM profile: M68k program code is conventional, but
final delivery may require multiple ROM images, byte/word interleaving, bank
layout, headers, and coordination with the Z80 and graphics assets.

Other board families belong in a data-driven board/profile layer, not as dozens
of LLVM triples:

* Capcom CPS-1/CPS-2;
* Sega System 16/System 18 and related boards;
* selected Namco, Konami, Taito, and Data East 68K systems;
* Atari Jaguar only for its 68000 supervisory program—the GPU/DSP are the
  primary performance targets.

Board profiles should describe address maps, ROM lanes, transforms, checksums,
secondary CPUs, and asset packers while reusing one M68k ELF compiler.

## Conventional object-format lane

The following historically important families should be supported, but they do
not presently justify bespoke native-container architecture. Most already had
PCC/GCC or can use known ELF, a.out, COFF, or close variants:

* Sun-2 and Sun-3 SunOS/BSD;
* HP 9000/200/300/400 HP-UX and BSD;
* Apollo Domain/OS;
* early SGI IRIS/IRIX systems;
* Sony NEWS 68K;
* AT&T UNIX PC/3B1;
* Tandy/Radio Shack Model 16 and 6000 Xenix;
* NCR Tower, Plexus, Fortune, WICAT, and other 68K Unix systems;
* A/UX, AMIX, Atari Unix, and Unix-like environments on the active machines;
* NetBSD, OpenBSD historical ports, Linux/m68k, Minix, FreeMiNT, and ELKS-like
  experiments where applicable;
* VxWorks, pSOS, VRTX, RTEMS, uClinux/ColdFire, and ordinary monitor/RTOS
  environments.

For these, the expected work is:

* a stable triple and data layout;
* CPU/FPU/ABI profiles;
* Clang driver and sysroot discovery;
* the necessary existing object-format relocation dialect;
* crt/runtime/libc integration;
* executable and shared-library tests in an emulator or surviving OS.

HP-UX 9000/300 is a useful example of the rule: its BFD backend identifies the
format as `a.out-hp300hpux` with unusual symbol and relocation details. That is
legacy-format compatibility work, not a new HUNK/PRC-style platform model.

Mach-O systems are intentionally excluded from this “easy known format” bucket:
although Mach-O is a known family, architecture-specific MC relocations, LLD,
fat files, historical dynamic loaders, debug support, and big-endian handling
justify the separate cross-architecture plan.

## Long-tail preservation ledger

These are intentionally recorded so they are not rediscovered from scratch.
They remain below the implementation cut line until research finds a compelling
software corpus, test oracle, or shared architectural payoff.

### Hosted or packaged systems

* CP/M-68K and Concurrent DOS 68K command files and BDOS ABI;
* Apple Lisa Office System and Lisa Workshop artifacts;
* General Magic Magic Cap packages on 68K-based communicators;
* Canon Cat native environment;
* Motorola VERSAdos and VME monitor ecosystems;
* UniFLEX and other early 68K Unix-like systems with nonstandard loaders;
* specialized industrial OS-9 descendants not covered by the main profile;
* Cisco IOS and other appliance firmware image families;
* proprietary workstation and CAD/media systems whose native development
  formats survive in archives.

### Embedded CPU families

* 683xx/CPU32 microcontrollers;
* DragonBall outside Palm OS;
* ColdFire generations and incompatible instruction/ABI profiles;
* 68HC000/68EC000 embedded systems;
* firmware, monitor, S-record, ROM, and boot-image targets.

These normally use `m68k-none-elf` or a ColdFire subtarget plus board/linker
profiles. A product firmware container is not automatically an LLVM object
format.

### Secondary-CPU systems

A system containing a 68000 does not necessarily warrant a primary M68k
platform target. Examples include machines where the 68K is an audio,
supervisory, or compatibility CPU. Record such support under the primary
platform's heterogeneous build rather than pretending the whole machine is a
68K target.

## Bridge kinds to reserve

The shared API catalog should remain extensible enough for later targets without
adding unused implementation now.

| Bridge kind | Candidate platforms |
| --- | --- |
| `direct-trap` | Classic Macintosh |
| `library-vector` | AmigaOS |
| `stack-trap` | Atari GEMDOS/BIOS/XBIOS, QDOS variants |
| `parameter-block-trap` | Atari AES/VDI |
| `system-trap` / `call-sequence` | Palm OS |
| `segmented-resource-call` | Palm OS and classic Mac far/segment profiles |
| `rom-vector` | TI-OS and firmware jump tables |
| `register-trap` | X68000 IOCS, OS-9, QDOS |
| `encoded-os-call` | Human68k DOS and similar inline call encodings |
| `dynamic-symbol` | NeXT shared libraries and conventional hosted systems |
| `hardware-register` | Optional generated MMIO helpers for ROM platforms |

Only implemented kinds belong in the validated public schema. This table is a
forward-compatibility ledger, not a request to weaken validation with generic
catch-all fields.

Mach-O relocation handling is not an API bridge kind. It belongs to MC, object,
LLD, and debugger architecture handlers described by the Mach-O plan.

## Recommended implementation order

1. Finish and validate the active Macintosh bootstrap.
2. Land the shared bridge-tagged catalog compatibility layer without changing
   Mac output.
3. Build Amiga HUNK and Atari TOS writers in parallel with their minimal CLI
   runtimes.
4. Add Palm OS as the fourth resource/trap-oriented hosted target.
5. Begin the cross-architecture Mach-O foundation, with native M68K objects and
   a static NeXT executable as the first new end-to-end gate.
6. Continue NeXT dynamic/Objective-C work while auditing or restoring PPC,
   PPC64, i386, ARM32, and the modern Mach-O regression matrix.
7. Bring up TI-OS packaging, startup, ROM-vector mappings, and the first
   calculator acceptance program.
8. Bring M88K, i860, HPPA, and SPARC Mach-O online as their CPU backends become
   usable; keep recognition support broader than the codegen set.
9. Choose OS-9 or QDOS according to available SDK material and emulator
   automation.
10. Activate X68000 only after the separate translation project publishes a
    reviewed executable/API corpus; do not block TI or the other targets on it.
11. Build Genesis and Neo Geo as reusable ROM/profile infrastructure.
12. Sweep the conventional Unix/RTOS matrix through triples, sysroots, and
    existing object formats.
13. Promote long-tail targets only after a concrete acceptance program and
    independent test oracle are identified.

## Main conclusion

Macintosh, Amiga, and Atari remain the correct active desktop priorities. Palm
OS is the next resource/trap sibling. Mach-O is now an LLVM-wide architecture
program, with M68K/NeXT as its first new platform client rather than a one-off
format conversion. The TI 68K calculators move into the first-class queue
before Sharp X68000/Human68k because their surviving toolchain and
English-accessible technical corpus provide a much lower-risk path to a correct
implementation.

X68000 remains important, but compiler work is explicitly gated on a separate,
reviewed Japanese documentation and translation project. OS-9/68K and QDOS
remain visible second-wave targets. Sega Genesis/Mega Drive remains the major
non-hosted omission, with Neo Geo and other arcade boards handled through
reusable ROM/profile infrastructure.
