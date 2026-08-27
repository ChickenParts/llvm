# Native classic 68k platform plan: Macintosh, Amiga, and Atari

Status: design RFC

This document extends the architecture established by the classic Macintosh
68k work in #1 to two additional native 68k platforms:

* Commodore Amiga computers running classic AmigaOS;
* Atari ST/TT/Falcon computers running TOS/GEM.

The goal is not merely to make Clang emit usable machine code. Each platform
must have a complete, testable path from C/C++ source to its native executable
container and to clean-room, generated operating-system API bindings.

## Decisions

1. **ELF remains a private staging format.** Clang and LLD continue to use the
   existing LLVM M68k ELF machinery internally. The artifact delivered to the
   target is native: Macintosh packaging for Mac, HUNK load files for Amiga,
   and TOS/GEM program files for Atari.
2. **Do not add HUNK or TOS as LLVM object formats in the bootstrap.** The
   native packagers consume a constrained, relocation-preserving ELF link
   image. Native relocatable-object and legacy-library interoperability are a
   later phase.
3. **Generalize the Macintosh API catalog rather than build unrelated SDKs.**
   The catalog keeps semantic declarations, layouts, constants, availability,
   and ABI dispatch metadata. Platform bridge adapters lower those facts to
   Mac traps, Amiga library vectors, or Atari traps/parameter blocks.
4. **Keep the public APIs native to each operating system.** Sharing the
   generator does not mean inventing a least-common-denominator API. Amiga
   source sees Exec/DOS/Intuition/graphics interfaces; Atari source sees
   GEMDOS/BIOS/XBIOS/AES/VDI interfaces.
5. **Use generated out-of-line M68k bridge stubs first.** Exact register and
   trap marshalling must not depend on fragile inline-assembly constraints.
   Dedicated LLVM calling conventions or attributes can follow after the ABI
   is stable and measured.
6. **Preserve a debuggable ELF sidecar.** Native files carry only the symbols
   or relocation information their loaders understand. The staging ELF keeps
   DWARF, full symbols, section metadata, and disassembly/debugger utility.
7. **Do not interrupt the active Macintosh implementation with a premature
   refactor.** Introduce a versioned shared schema and compatibility adapter;
   migrate the Mac catalog only after Amiga and Atari prove the abstraction.

## Scope

### Initial scope

* Big-endian M68k, with `m68000` and soft-float as the compatibility baseline.
* 32-bit pointers and `long`, 16-bit `short`, and 16-bit aggregate alignment.
* A modern 32-bit `int` C ABI for generated code; operating-system structures
  and APIs use explicit-width typedefs.
* Static, single-process native executables.
* Minimal freestanding startup and compiler runtime support.
* Clean-room generated headers, bridge stubs, manifests, mocks, and tests.
* CLI and one native GUI smoke program on each platform.

### Deferred scope

* A legacy 16-bit-`int` mode for source compatibility with selected historical
  Macintosh and Atari compilers.
* C++ exceptions, RTTI, TLS, dynamic C++ runtime, and a complete hosted libc.
* Native HUNK or DRI/GST relocatable-object emission from LLVM MC.
* Direct linking against arbitrary legacy object libraries.
* Amiga A4/base-relative small-data, overlays, resident libraries/devices,
  and advanced CHIP/FAST memory placement.
* Atari desk accessories, MiNT shared libraries, and every vendor-specific
  extension.

## One compilation pipeline, three native outputs

```text
C/C++/assembly
      |
      v
Clang M68k frontend and code generator
      |
      v
ELF/M68k relocatable objects
      |
      v
LLD constrained final link + retained relocations + ELF/DWARF sidecar
      |
      +---------------------+----------------------+-------------------+
      |                     |                      |
      v                     v                      v
Mac packager          Amiga HUNK packager     Atari TOS packager
CODE/resources        loadable hunks          PRG/TOS/TTP/ACC image
```

The constrained link has a platform linker script and retains the relocation
records required by the native loader. Each packager must reject input it
cannot translate; it must never silently truncate, guess, or leave an
unrelocated address in the output.

The shared code should initially be small and mechanical:

* ELF32 big-endian reader and validation;
* M68k relocation classification;
* section/symbol lookup helpers;
* deterministic diagnostics;
* API catalog model, schema validation, and common header-layout generation;
* test fixtures and manifest conventions.

Container writing, startup policy, resource handling, and API bridge lowering
remain platform modules.

## Target identities and ABI contract

Proposed canonical target triples are:

```text
m68k-apple-classic
m68k-commodore-amigaos
m68k-atari-tos
```

The bootstrap may recognize the vendor and OS spelling directly, as the Mac
work currently recognizes `classic`. Before driver integration is considered
complete, `Triple` should gain stable Commodore/Atari and AmigaOS/TOS identities
rather than spreading string comparisons throughout Clang.

The triple identifies the source/ABI platform; it does **not** select a native
LLVM object writer. Its internal object format remains ELF.

Common baseline ABI properties:

* big-endian;
* 8-bit bytes, 16-bit shorts, 32-bit integers/longs/pointers;
* 16-bit scalar and aggregate alignment unless an API layout explicitly says
  otherwise;
* 64-bit `double` and `long double` in the bootstrap;
* M68000-safe instructions and no mandatory FPU;
* the normal LLVM M68k C calling convention for calls between compiled
  functions;
* platform bridge stubs for operating-system entry points.

CPU/FPU selection (`68020`, `68030`, `68040`, `68060`, `68881`, and so on) is
orthogonal to OS API availability. OS version/profile selection must therefore
remain a sysroot/catalog option rather than being encoded in the triple.

## Declarative API mapping v2

The Macintosh catalog already provides the important model: describe API
semantics and ABI facts in data, then generate declarations, implementation
bridges, mocks, and conformance tests. Version 2 should make the bridge a tagged
union instead of assuming every function is a direct Mac trap.

### Shared declaration facts

Each catalog entry can describe:

* native header and symbol name;
* return and parameter types;
* fixed-width typedefs, aliases, enums, constants, and packed structures;
* field order, size, alignment, and static layout assertions;
* callback signatures and callback calling convention;
* minimum OS or library version;
* public/private/imported status and source provenance;
* bridge kind and kind-specific marshalling metadata;
* mock behavior, captured inputs, deterministic outputs, and injected errors.

### Bridge kinds

| Bridge kind | Platform use | Required ABI facts |
| --- | --- | --- |
| `direct-trap` | Macintosh Toolbox/OS traps | trap word(s), selector, stack/register arguments, Pascal cleanup, result locations |
| `library-vector` | Amiga Exec-style libraries/devices/resources | base source, A6 setup, negative vector offset, exact Dn/An argument registers, results and clobbers |
| `stack-trap` | Atari GEMDOS, BIOS, XBIOS | trap number, selector word, ordered 16/32-bit stack cells, cleanup size, D0 result and clobbers |
| `parameter-block-trap` | Atari AES and VDI | trap number, dispatch value, parameter-block register, array/control layout, input/output index maps and counts |

A bridge is an implementation description, not part of the public C type. The
generator can therefore offer the same native declaration in several modes:

* declaration-only compatibility header;
* production out-of-line assembly thunk;
* optional optimized inline form after validation;
* host-side mock/capture implementation;
* ABI manifest used by tests and external tools.

Illustrative Amiga entry:

```json
{
  "name": "ExampleCall",
  "bridge": {
    "kind": "library-vector",
    "library": "example.library",
    "base_symbol": "ExampleBase",
    "base_register": "a6",
    "vector_offset": -42,
    "arguments": [
      { "parameter": "object", "location": "a0" },
      { "parameter": "flags", "location": "d0" }
    ],
    "results": [{ "location": "d0" }]
  }
}
```

Illustrative Atari AES entry:

```json
{
  "name": "example_aes_call",
  "bridge": {
    "kind": "parameter-block-trap",
    "trap": 2,
    "dispatch": { "register": "d0", "value": 200 },
    "block": { "register": "d1", "family": "aes" },
    "opcode": 123,
    "intin": [{ "parameter": "value", "index": 0 }],
    "intout": [{ "result": "status", "index": 0 }]
  }
}
```

The schema must use `oneOf` definitions for bridge-specific fields so malformed
catalog entries fail at generation time rather than producing subtly wrong
assembly.

### Proposed source tree

```text
llvm/utils/m68k-platform/
  README.md
  elf.py
  relocations.py
  api/
    catalog.schema.json
    model.py
    generate_common.py
    tests/

llvm/utils/mac68k/
  api/                    # remains in place during compatibility migration

llvm/utils/amiga68k/
  amiga68k_link.py
  api/
  include/
  runtime/
  tests/

llvm/utils/atari68k/
  atari68k_link.py
  api/
  include/
  runtime/
  tests/
```

The final names may change, but the ownership boundary should not: shared code
parses staging ELF and catalog semantics; platform code owns native policy.

## AmigaOS platform

### Native output: HUNK load files

The first `amiga68k_link.py` writer should support the smallest useful AmigaDOS
load-file subset:

* `HUNK_HEADER` and its hunk-size table;
* `HUNK_CODE`, `HUNK_DATA`, and `HUNK_BSS`;
* `HUNK_RELOC32` grouped by target hunk;
* `HUNK_END`;
* four-byte padding and strict big-endian serialization;
* generic, CHIP, and FAST memory flags where explicitly requested;
* optional symbol/debug hunks only after the load path is proven.

The input ELF should retain `R_68K_32` relocations. The packager maps every
source section to a source hunk, resolves its target symbol to a target hunk and
offset, rewrites the stored addend to a hunk-relative value, and emits a loader
relocation group. PC-relative references must already be resolvable within an
appropriate hunk; unsupported cross-hunk or narrow relocations are fatal.

Initial section policy:

* `.text` and read-only data -> code hunk;
* writable initialized data -> data hunk;
* zero-fill/common data -> BSS hunk;
* constructors, custom memory classes, and overlays -> rejected until their
  runtime semantics are implemented.

A later profile can map explicit section names such as `.data.chip` and
`.bss.chip` into separately flagged hunks. A4/base-relative small-data is a
separate ABI feature and is not the bootstrap default.

### Startup and runtime

The first executable profile is an AmigaDOS CLI program. Its runtime must:

* enter with an OS-valid stack and preserve required registers;
* obtain `SysBase` using the native system convention;
* establish any generated library-base globals;
* initialize BSS and the compiler runtime;
* expose command-line data without assuming a hosted Unix process model;
* call `main` and return through the native process-exit path;
* provide only the compiler-rt arithmetic helpers actually required by M68k.

Workbench startup, `WBStartup`, icon/tool-type integration, resident programs,
libraries, devices, and resources follow after the CLI path is stable.

### API mapping

Amiga APIs are primarily library-vector calls. Generated thunks must model:

* the library/device/resource name and minimum version;
* where the base pointer comes from;
* saving and loading A6;
* the negative library-vector offset;
* exact D0-D7/A0-A5 parameter assignments;
* result register(s), condition-code effects, and clobbers;
* public/private vectors and aliases;
* optional explicit-base wrappers for code that does not want global base
  symbols.

The first importer should understand Amiga `.fd` descriptors: base name, bias,
public/private ranges, function names, argument names, and register lists. SFD
support can follow. User-supplied SDK headers may provide type declarations,
but the checked-in catalog and generated headers retain only independently
expressed semantic facts, matching the Macintosh clean-room policy.

API tranches:

1. Exec and DOS: memory, libraries, lists, messages, tasks, files, locks, basic
   process/CLI functions.
2. Intuition and graphics: screen/window lifecycle, IDCMP/event handling,
   drawing, text, bitmaps, and fonts sufficient for a native window demo.
3. Utility/tag APIs, GadTools, ASL, clipboard/console/timer devices, resources,
   and Workbench integration.

Function availability belongs on each catalog entry. The initial catalog should
be able to generate a conservative AmigaOS 1.3-compatible core and a broader
3.1-era profile without duplicating declarations.

### Amiga acceptance programs

1. A freestanding CLI program writes a line through DOS, returns a nonzero
   status on request, and runs under at least one independent loader/emulator.
2. An Exec/DOS catalog test verifies every generated vector offset, register
   assignment, and clobber manifest without executing on an Amiga.
3. An Intuition program opens a window, receives an event, draws text or a
   primitive, and closes cleanly.
4. The same source can be linked with mocks on the host, where tests inspect
   the selected library/vector and marshalled arguments.

## Atari TOS/GEM platform

### Native output: TOS program files

`atari68k_link.py` initially emits the common TOS program image used by `.PRG`,
`.TOS`, and `.TTP` files:

* 28-byte big-endian header beginning with `0x601a`;
* text, data, and BSS sizes;
* optional symbol-table size;
* reserved/program-flags fields and relocation-present marker;
* contiguous text and data payload;
* optional symbols;
* the native relocation stream: first 32-bit text-relative offset followed by
  byte deltas, including the extended-delta escape and zero terminator.

Only sorted 32-bit absolute relocations in text/data are accepted initially.
The packager must detect duplicate, out-of-range, unaligned, narrow, and
unsupported PC-relative relocations. A no-relocation image is represented using
the native absolute-image convention, not by emitting an ambiguous empty
stream.

The default program flags should be conservative and explicitly documented.
Fast-load, alternate-RAM, TT/Falcon, and MiNT-related flags become named command
line options with tests rather than magic defaults. DRI/GST symbols are deferred;
the ELF sidecar remains the primary debug artifact.

The file extension selects launch convention, not a different compiler ABI:

* `.TOS` and `.TTP` for console-oriented programs;
* `.PRG` for GEM applications;
* `.ACC` only after desk-accessory startup/lifetime behavior is implemented.

### Startup and runtime

The bootstrap TOS runtime must:

* decode and validate the OS-provided basepage/command environment;
* establish stack and BSS state without assuming Unix `crt0`;
* optionally release unused TPA memory through GEMDOS;
* translate the command tail/environment into the documented `main` profile;
* terminate through GEMDOS with the program's result;
* keep console startup separate from AES application initialization.

The first executable should be a console `.TOS` or `.TTP` program. A GEM `.PRG`
profile then adds `appl_init`/shutdown and the AES event loop.

### API mapping

Atari requires two ABI families.

#### GEMDOS, BIOS, and XBIOS

These are stack-based trap calls. The catalog records:

* trap vector (`#1`, `#13`, or `#14`);
* 16-bit selector;
* each argument's native 16- or 32-bit stack cell;
* exact push order and caller cleanup byte count;
* D0 result interpretation, error conventions, and clobbers.

Generated assembly avoids host-C promotion and padding mistakes. The mock form
records a logical call plus the lowered stack image so tests can verify both.

#### AES and VDI

These use trap `#2` with parameter blocks and control arrays. The catalog must
map a pleasant native C declaration to:

* AES or VDI opcode/subopcode;
* control counts and handle fields;
* `intin`, `intout`, `addrin`, `addrout`, `ptsin`, and `ptsout` indices;
* pointer and longword packing across 16-bit arrays;
* parameter-block address register/dispatch register setup;
* outputs copied back to pointer or return-value parameters.

This is exactly where a declarative mapper is more valuable than a hand-written
header full of macros: one mapping can generate the native thunk, a host mock,
an ABI manifest, array-bound checks, and test vectors.

API tranches:

1. GEMDOS, BIOS, and XBIOS file/console/process/time/memory calls.
2. AES application, event, window, menu, form, object, resource, and shell
   calls sufficient for a complete window/event-loop demo.
3. VDI workstation, text, primitive, attribute, raster, and input calls.
4. Later TOS-version, TT/Falcon, EmuTOS, and MiNT extensions behind explicit
   availability profiles.

### GEM resources

A clean-room `.RSC` compiler/inspector should follow the first AES/VDI demo. It
plays the same role for Atari GUI programs that resource support plays for the
Mac work: deterministic native data generation, layout inspection, manifests,
and round-trip tests. It is not a prerequisite for the initial hand-constructed
window demo.

### Atari acceptance programs

1. A `.TOS`/`.TTP` program prints through GEMDOS, receives its command tail,
   returns a selected status, and runs headlessly under EmuTOS/Hatari or an
   equivalent independent implementation.
2. Trap-stack tests verify selectors, argument widths/order, cleanup, results,
   and clobbers for every generated GEMDOS/BIOS/XBIOS entry.
3. A `.PRG` initializes AES, opens a window, processes one or more events, uses
   VDI to draw, closes, and calls the matching shutdown path.
4. The GUI source links against host mocks so tests can inspect AES/VDI array
   contents without launching an emulator.

## Validation strategy

Every layer needs both positive and negative tests.

### Host tests

* JSON-schema validation and generator golden files;
* fixed-width type and structure layout assertions;
* generated-header C and C++ compile tests;
* bridge manifest tests;
* exact assembly checks for register, stack, trap, and vector sequences;
* HUNK and TOS serializer/parser round trips;
* malformed ELF, unsupported relocation, overflow, duplicate relocation,
  alignment, and truncated-container diagnostics;
* deterministic-output tests.

### Independent compatibility checks

Mandatory CI should not depend on third-party tools, but development and release
validation should compare tiny outputs with independent implementations:

* HUNK inspection/loading through tools such as amitools/vamos and a full Amiga
  emulator;
* TOS loading through EmuTOS/Hatari and comparison with established TOS linker
  output;
* API mappings checked against independently sourced interface descriptions and
  user-supplied SDK imports.

### Regression rule

No shared-schema or ELF-reader extraction is complete until the existing Mac
catalog, mock, packaging, and emulator-oriented tests pass unchanged. The Mac
implementation is the first client and regression oracle, not disposable
prototype code.

## Milestones and parallel work

### M0: RFC and fixtures

* Land this plan.
* Inventory reusable Mac catalog/linker behavior and freeze representative
  fixture outputs.
* Add tiny reference ELF files containing each supported M68k relocation.

### M1: Shared catalog and ELF substrate

* Add bridge-tagged schema v2 and a v1 Mac compatibility reader.
* Extract only the tested ELF/relocation helpers required by more than one
  packager.
* Generate common declarations/layout assertions and per-platform bridge
  manifests.

### M2A: Amiga CLI bootstrap

* Recognize the Amiga target identity and data layout.
* Add constrained linker script, HUNK writer/parser, and relocation tests.
* Add CLI `crt0`, minimal compiler runtime, and DOS-output smoke program.

### M2B: Atari CLI bootstrap

* Recognize the Atari target identity and data layout.
* Add constrained linker script, TOS writer/parser, and relocation tests.
* Add console `crt0`, minimal compiler runtime, and GEMDOS-output smoke program.

M2A and M2B can proceed in parallel once the shared ELF fixture contract is
fixed.

### M3A: Amiga API substrate

* Add FD importer and library-vector generator.
* Land Exec/DOS core catalogs, headers, mocks, and conformance tests.
* Run the CLI smoke program through generated APIs rather than handwritten
  assembly.

### M3B: Atari API substrate

* Add stack-trap generator and GEMDOS/BIOS/XBIOS catalog.
* Add AES/VDI parameter-block generator.
* Run console and minimal GUI smoke programs through generated APIs.

### M4: Native GUI applications

* Amiga Intuition/graphics window demo.
* Atari AES/VDI window demo.
* Host-mocked event and graphics tests for both.

### M5: Packaging and ecosystem compatibility

* Amiga Workbench startup/icons, memory-class sections, optional HUNK symbols,
  and A4 small-data investigation.
* Atari `.RSC`, desk-accessory profile, DRI symbols, and advanced program flags.
* Evaluate native relocatable-object/library readers without changing the
  default ELF staging path.

## Initial implementation issue split

Shared:

* Generalize catalog schema to tagged bridge adapters.
* Extract and test ELF32/M68k relocation substrate.
* Add target-profile/version and provenance support.
* Add common generated-SDK manifest and mock-dispatch contracts.

Amiga:

* Add target identity/data-layout tests.
* Implement HUNK writer, reader, dumper, and negative tests.
* Implement AmigaDOS CLI startup.
* Implement FD/SFD semantic importer.
* Generate library-vector thunks and mocks.
* Add Exec/DOS, then Intuition/graphics catalog tranches.

Atari:

* Add target identity/data-layout tests.
* Implement TOS writer, reader, dumper, and negative tests.
* Implement basepage/console startup.
* Generate GEMDOS/BIOS/XBIOS stack traps and mocks.
* Generate AES/VDI parameter-block thunks and mocks.
* Add GEM GUI and resource tranches.

## Questions to settle with executable tests

These are design choices, not blockers for M0:

* Whether Commodore/Atari and AmigaOS/TOS should immediately become formal
  `Triple` enum values or begin as narrowly contained string identities.
* The exact common data layout to share with Mac versus platform-specific
  alignment exceptions.
* Whether any legacy `-mshort` compatibility mode is worth backend complexity.
* The Amiga library-base policy exposed by generated headers: global base,
  explicit base, or both.
* When A4 small-data pays for its ABI and relocation complexity.
* The safest default Atari program flags across original TOS and EmuTOS.
* Which OS versions define the checked-in conservative and extended profiles.
* Whether native legacy object readers belong in LLD, standalone conversion
  tools, or both after the executable path is complete.

Each question should be answered by a minimized binary, a loader/API fixture,
and a test—not by silently inheriting one historical toolchain's behavior.

## Reference implementations used for format and ABI study

These are references for independently re-expressing semantic facts, not code
or header sources to copy into the generated SDKs:

* Macintosh implementation in this repository: `llvm/utils/mac68k/`.
* vlink Atari writer: <https://github.com/8l/vlink/blob/master/t_ataritos.c>.
* vlink Amiga HUNK definitions: <https://github.com/8l/vlink/blob/master/amigahunks.h>.
* amitools FD parser: <https://github.com/cnvogelg/amitools/blob/master/amitools/fd/FDFormat.py>.
* FreeMiNT trap bindings: <https://github.com/freemint/mintlib/blob/master/include/mint/osbind.h>.
* gemlib AES bridge: <https://github.com/freemint/gemlib/blob/master/gem_aesP.h>.
* gemlib VDI bridge: <https://github.com/freemint/gemlib/blob/master/gem_vdiP.h>.
