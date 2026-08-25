# Classic 68K Macintosh support

This directory provides an end-to-end classic Mac OS path for LLVM's M68k
backend. LLVM keeps normal big-endian ELF32/M68k objects and deterministic
archives through compilation and static linking, then serializes resident and
optional extension images into the `CODE` resources loaded by the classic
Segment Manager.

This is deliberately **not** a Mach-O target. Classic 68K Segment Manager
applications are resource-fork executables. Retaining ELF until the final
packaging step keeps LLD, LTO, `llvm-ar`, `llvm-readobj`, `llvm-nm`, and
`llvm-objdump` useful without putting an ELF parser on the old Macintosh.

See [FORMATS.md](FORMATS.md) for the format boundary,
[RESOURCES.md](RESOURCES.md) for source-controlled application resources, and
[SEGMENTS.md](SEGMENTS.md) for the near-model multi-`CODE` pipeline.

## Turnkey in-tree toolchain

A separate repository is not required. Compiler changes, the Clang driver,
linker frontend, startup/runtime sources, clean-room headers, resource tools,
packagers, verifiers, tests, and installation rules live in this LLVM tree.
When Clang is configured with the M68k backend, a normal installation exposes:

```text
clang --target=m68k-apple-classic
mac68k-link
llvm-mac68k-pack
llvm-mac68k-rez
llvm-mac68k-verify
llvm-mac68k-segment
```

Typical configuration and installation:

```sh
cmake -G Ninja -S llvm -B build \
  -DLLVM_ENABLE_PROJECTS='clang;lld' \
  -DLLVM_TARGETS_TO_BUILD='X86' \
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD='M68k' \
  -DCMAKE_BUILD_TYPE=Release
ninja -C build clang ld.lld llvm-ar mac68k-toolchain
cmake --install build --prefix "$HOME/.local"

"$HOME/.local/bin/clang" \
  --target=m68k-apple-classic \
  hello.c \
  -o Hello.bin
```

`ninja -C build install-mac68k-toolchain` installs only the target payload.
For source-tree development, `MAC68K_RUNTIME_DIR` can point a build-tree Clang
at `llvm/utils/mac68k`.

Only nonredistributable material belongs outside the toolchain: Macintosh ROM
images, System software, and proprietary historical SDK snapshots.

## Output representations

Normal Clang links emit one of five single-path representations. The installed
packer additionally emits AppleDouble pairs:

| Format | Native Clang option | Packer option |
|---|---|---|
| MacBinary III | default | `--format macbinary` |
| MacBinary II | `-Wl,--mac68k-format,macbinary2` | `--format macbinary2` |
| AppleSingle v2 | `-Wl,--mac68k-format,applesingle` | `--format applesingle` |
| BinHex 4.0 | `-Wl,--mac68k-format,binhex` | `--format binhex` |
| Raw resource fork | `-Wl,--mac68k-format,resource-fork` | `--format resource-fork` |
| AppleDouble v2 | use the installed packer | `--format appledouble` |

Examples:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c -o Hello.as

clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,binhex \
  hello.c -o Hello.hqx

llvm-mac68k-pack \
  --format appledouble \
  linked.elf -o Linked
# Produces Linked and ._Linked.
```

`llvm-mac68k-verify` auto-detects MacBinary II/III, AppleSingle, BinHex 4.0,
raw resource forks, AppleDouble headers, and AppleDouble pairs. Set
`SOURCE_DATE_EPOCH` for reproducible metadata output.

## Objects, archives, and LTO

Compile-only output is ordinary ELF32/M68k. Static libraries are deterministic
Unix archives containing ELF objects or LLVM bitcode:

```sh
clang --target=m68k-apple-classic -c helper.c -o helper.o
llvm-ar rcsD libhelper.a helper.o
clang --target=m68k-apple-classic main.c libhelper.a -o Application.bin
```

Relocatable partial links remain ELF. Historical MPW object compatibility is an
optional importer problem, not a prerequisite for an LLVM-native project.

## Application resources

The clean-room resource compiler accepts deterministic raw-data declarations
for arbitrary resource types, signed IDs, names, attributes, and payloads.
Source files can be compiled as part of the normal final link:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-source,Resources.r \
  -Wl,--mac68k-input-resource-source,MoreResources.r \
  hello.c -o Hello.bin
```

Prebuilt resource forks remain repeatable inputs and may be mixed with source:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-source,Menus.r \
  -Wl,--mac68k-input-resource-fork,Icons.rsrc \
  hello.c -o Hello.bin
```

An explicit intermediate is also available:

```sh
llvm-mac68k-rez compile Resources.r -o Resources.rsrc
llvm-mac68k-rez decompile Resources.rsrc -o Resources.canonical.r
```

Types, signed IDs, names, attributes, and payloads are preserved. Collisions,
including attempts to replace generated `CODE` or `SIZE` records, are errors.
Resource source is rejected with `-r` or `--relocatable`, because a partial ELF
link has no classic resource-packaging stage. See [RESOURCES.md](RESOURCES.md)
for the language and round-trip contract.

## Single resident image

Without a segment manifest, the final application contains:

- `CODE 0`, with one launch entry;
- locked and preloaded `CODE 1`, containing startup, code, constants, writable
  data, BSS, C/C++ initialization state, and the rebase table;
- `SIZE -1`, plus application resources.

The resident image is a movable near-model segment limited to 32 KiB including
its four-byte Segment Manager header, runtime header, image, and rebase table.
A4 is the resident image/data base and A5 remains the Macintosh application
world.

## Multiple near-model CODE segments

A versioned manifest adds extension `CODE` resources while preserving the
resident A4 data world:

```json
{
  "version": 1,
  "resident_exports": ["ResidentBump"],
  "segments": [
    {
      "id": 2,
      "elf": "segment2.elf",
      "exports": [
        {
          "name": "SegmentedAdd",
          "symbol": "__mac68k_segment_2_SegmentedAdd"
        }
      ],
      "imports": ["ResidentBump"]
    }
  ]
}
```

Build the extension and final application:

```sh
clang --target=m68k-apple-classic \
  -c segmented-extension.c -o extension.o

llvm-mac68k-segment link segments.json \
  --segment 2 -- extension.o

clang --target=m68k-apple-classic \
  -Wl,--mac68k-segment-manifest,$PWD/segments.json \
  segmented-main.c -o Application.bin
```

The toolchain supports normal C calls from resident code to extension exports,
from an extension to explicitly exported resident functions, and between
extension segments. It generates local A5 tail-jump veneers and keeps every
segment's jump-table entries contiguous.

Extension images currently contain code and read-only constants only. Writable
globals, BSS, constructors, TLS, GOT/PLT state, absolute relocations, and
unresolved imports are rejected. Each extension remains individually limited
to the near-model 32 KiB envelope. Long-lived function pointers to veneers in
unloadable segments are not yet unload/reload safe.

## Runtime and language support

The current target includes:

- M68000 static non-PIC code generation;
- load-time rebasing of internal `R_68K_32` references in the resident image;
- 32-bit multiply/divide/remainder and core memory/string helpers;
- self-contained 64-bit multiply, signed/unsigned divide and remainder,
  shifts, negation, and comparisons implemented entirely on 32-bit halves;
- 32/64-bit leading/trailing-zero counts, population count, parity,
  find-first-set, and byte swaps;
- reporting signed multiply overflow plus trapping add, subtract, multiply,
  negate, and absolute-value helpers for 32- and 64-bit integers;
- integer-only IEEE-754 binary32 and binary64 addition, subtraction,
  multiplication, division, and negation with round-to-nearest, ties-to-even,
  including signed zero, subnormal, infinity, and quiet-NaN handling;
- integer-only IEEE-754 binary32/binary64 ordered and unordered comparisons;
- integer-only IEEE-754 binary32/binary64 conversions for signed and unsigned
  32/64-bit values, floating-to-integer conversion, and float/double widening
  and narrowing with round-to-nearest, ties-to-even;
- C `atexit`, `exit`, `_Exit`, `abort`, assertion diagnostics, and propagation
  of a returning `main` through the common teardown path;
- global and function-local C++ construction/destruction support, including
  reverse registration order shared with C `atexit` callbacks;
- Clang freestanding headers plus clean-room Macintosh scalar/string types;
- initial classic Pascal fixed scalar/pointer parameters with left-to-right
  layout and callee pop;
- manually bridged `SysBeep`, `DebugStr`, `Debugger`, and `ExitToShell` traps.

The integer, conversion, comparison, and soft-float modules disable Clang
optimization locally so an optimized toolchain build cannot recombine
intentionally split operations into recursive compiler libcalls, floating
operations/conversions, or bit/overflow intrinsics. LLD function-section
garbage collection removes helpers an application does not use.

Binary32 and binary64 arithmetic currently implement the default IEEE rounding
direction only and do not expose floating-point exception/status flags.

GOT/PLT code, TLS, exceptions, Pascal result slots/aggregates, and general
Toolbox callback thunks remain intentionally rejected or unimplemented rather
than silently approximated.

## Inspectable intermediates

The resident linked ELF is the host-side symbols/DWARF sidecar:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-emit-elf,Application.elf \
  hello.c -o Application.bin

llvm-readobj --sections --relocations --symbols Application.elf
llvm-objdump -d Application.elf
llvm-mac68k-verify Application.bin
```

Each extension manifest entry likewise names a separately linked and validated
ELF staging image.

## Remaining turnkey work

The required LLVM-native object and executable format chain is present. The
largest remaining gaps are:

1. automatic compiler/linker partitioning and a distinct far-model ABI;
2. unload/reload-safe procedure descriptors and segment-aware writable data;
3. typed resource templates, includes, expressions, and macro preprocessing on
   top of the lossless raw-data compiler;
4. complete Pascal results, aggregates, procedure pointers, callbacks, and
   Toolbox ABI bridges;
5. broader Toolbox headers and tested libraries;
6. floating-environment/status support, then small libc/libc++ profiles;
7. HFS/DC42 deployment images and automated System 6/System 7 launch tests;
8. executable-resource profiles such as `DRVR`, `INIT`, definition procedures,
   and HyperCard externals;
9. optional MPW imports and MacsBug symbols;
10. a separate later CFM-68K/PEF target;
11. native C++ replacements for the installed Python host tools.
