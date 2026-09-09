# Explicit near-model CODE segments

The multi-segment pipeline keeps LLVM's normal ELF32/M68k objects and archives
through compilation and static linking. A versioned manifest describes
position-independent extension images, their exports and imports, and optionally
the ordered LLD inputs used to build each image. The classic Mac linker frontend
then generates A5 jump-table veneers, links the resident `CODE 1` image, builds
or validates every extension image, emits the additional `CODE` resources, and
rebuilds `CODE 0`.

The current implementation supports ordinary C calls in every useful direction:

- resident `CODE 1` code calling an extension export;
- an extension calling an explicitly exported resident function;
- an extension calling an export in another extension segment.

All three use the same M68k C stack ABI. The toolchain creates local tail-jump
veneers where needed; user code declares and calls normal C functions.

## Why generated veneers use `JMP`

Classic near-model intersegment calls enter the application jump table through
A5. A veneer is called normally by generated C code, but the veneer
**tail-jumps** to the executable portion of the corresponding jump-table entry:

```asm
SegmentedAdd:
        jmp     (50,%a5)
```

Using `JSR` in the veneer would push a second return address and move all
stack-passed C arguments. Tail-jumping preserves the caller's original return
address and argument layout while allowing `_LoadSeg` to load the destination
`CODE` resource on demand.

## Manifest

A JSON manifest defines resident entries, extension images, exports, imports,
and optional build inputs:

```json
{
  "version": 1,
  "resident_exports": [
    "ResidentBump"
  ],
  "segments": [
    {
      "id": 2,
      "elf": "build/graphics-segment.elf",
      "inputs": [
        "build/graphics.o",
        "-Lbuild/lib",
        "-lgeometry"
      ],
      "exports": [
        {
          "name": "DrawScene",
          "symbol": "__mac68k_segment_2_DrawScene"
        }
      ],
      "imports": [
        "ResidentBump"
      ]
    },
    {
      "id": 3,
      "elf": "build/measurement-segment.elf",
      "inputs": [
        "build/measurement.o"
      ],
      "exports": [
        "MeasureScene"
      ],
      "imports": [
        {
          "name": "DrawScene",
          "symbol": "CallDrawScene"
        }
      ]
    }
  ]
}
```

Segment IDs start at 2 because `CODE 1` is the resident runtime image. Jump-table
order is deterministic:

1. the application launch entry;
2. `resident_exports`, in manifest order;
3. extension exports, grouped by numeric segment ID and then manifest order.

Every segment therefore receives one contiguous run of jump-table entries, as
required by its four-byte Segment Manager header.

A string export or import uses the same public and implementation/local symbol.
The object form can provide a distinct symbol:

```json
{
  "name": "DrawScene",
  "symbol": "__mac68k_segment_2_DrawScene"
}
```

For an export, `name` is the public jump-table name and `symbol` is the actual
implementation in that ELF image. For an import, `name` selects a public entry
and `symbol` names the local veneer that satisfies the extension's reference.

`inputs` is an ordered list of arguments passed to LLD before the managed output
option. Ordinary object, archive, and response-file paths are resolved relative
to the manifest directory. Relative `-Lpath` and `--library-path=path` values are
also normalized there. Other linker options, including archive groups and
`-lfoo`, retain their order and spelling. The manifest cannot override the
managed output, linker script, link mode, or executable type.

Omitting `inputs` keeps the historical prelinked-sidecar behavior: the `elf`
path must already exist and is read and validated without being rebuilt. A
single manifest may mix rebuilt and prelinked extension segments.

`MacSegments.h` supplies a collision-free implementation naming helper:

```c
#include <MacSegments.h>

int DrawScene(int mode);

int MAC68K_SEGMENT_IMPLEMENTATION(2, DrawScene)(int mode) {
  return mode + 1;
}
```

Resident exports are ordinary functions. The final linker retains them even if
they are referenced only by extension import veneers:

```c
int ResidentBump(int value) { return value + 1; }
```

An extension simply declares and calls the imported function:

```c
int ResidentBump(int value);

int MAC68K_SEGMENT_IMPLEMENTATION(2, DrawScene)(int mode) {
  return ResidentBump(mode);
}
```

## Preferred build flow

Compile extension translation units to ordinary ELF objects:

```sh
clang --target=m68k-apple-classic \
  -c graphics.c -o build/graphics.o
clang --target=m68k-apple-classic \
  -c measurement.c -o build/measurement.o
```

When those paths are listed in each segment's `inputs`, the normal Clang final
link automatically builds the extension ELFs before packaging the application.
No separate segment-link command is required:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-segment-manifest,$PWD/segments.json \
  -Wl,--mac68k-emit-elf,$PWD/Application.elf \
  main.c -o Application.bin

llvm-mac68k-verify Application.bin
```

The linker frontend reuses the exact Clang and LLD paths supplied by the native
Clang driver. Standalone tools can instead use `--clang`, `--ld-lld`,
`MAC68K_CLANG`, or `MAC68K_LD_LLD`.

`--mac68k-segment-manifest` is a final-application option. It is rejected with
`-r` or `--relocatable`, because a partial ELF link has no resource-fork
packaging stage.

The normal output controls continue to work for segmented links:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-segment-manifest,$PWD/segments.json \
  -Wl,--mac68k-format,binhex \
  -Wl,--mac68k-resource-fork,$PWD/Application.rsrc \
  main.c -o Application.hqx
```

Imported menus, icons, dialogs, strings, and private resources are preserved.
MacBinary II/III, AppleSingle, BinHex 4.0, and raw resource-fork outputs use the
same manifest pipeline. AppleDouble remains available from the low-level packer.

## Explicit and low-level build flow

The individual stages remain exposed for debugging, inspection, CI, and
alternative build systems.

Build every segment which has manifest `inputs`, while validating existing ELF
sidecars for entries without them:

```sh
llvm-mac68k-segment build segments.json \
  --print-commands
```

Build only one segment from its manifest inputs:

```sh
llvm-mac68k-segment link segments.json \
  --segment 2
```

The older command-line input form remains available, but it is mutually
exclusive with an `inputs` array for that segment:

```sh
llvm-mac68k-segment link segments.json \
  --segment 2 -- build/graphics.o -Lbuild/lib -lgeometry
```

Both `build` and `link` automatically generate and assemble local import veneers
before invoking LLD.

Generate resident extension-export veneers directly:

```sh
llvm-mac68k-segment stubs segments.json -o resident-stubs.s
```

Generate one extension's import veneers directly:

```sh
llvm-mac68k-segment imports segments.json \
  --segment 2 -o code2-imports.s
```

Link an ordinary single-segment application containing the resident veneers and
retain its resident ELF sidecar:

```sh
clang --target=m68k-apple-classic \
  main.o resident-stubs.o \
  -Wl,--mac68k-emit-elf,$PWD/Application.elf \
  -o Application.base.bin
```

Repack the base application with the extension images named by the manifest:

```sh
llvm-mac68k-segment pack \
  Application.base.bin segments.json \
  --resident-elf Application.elf \
  --format binhex \
  -o Application.hqx

llvm-mac68k-segment verify Application.hqx
```

`pack` also honors manifest `inputs`, rebuilding those extension images before
resource serialization. `--resident-elf` is required when the manifest contains
`resident_exports`. Before trusting any resident symbol offset, the repacker
compares the sidecar's exact `.mac68k.image` bytes, entry point, and complete
load-time rebase set with the already packaged `CODE 0`/`CODE 1` runtime
identity. A stale sidecar, an ELF belonging to another application, or a sidecar
with different relocation semantics is rejected. A manifest without
`resident_exports` must omit the option.

The repacker preserves non-`CODE` resources, Finder name and creator metadata,
and the original single-file transport by default. `--format` can explicitly
select MacBinary II/III, AppleSingle, BinHex 4.0, AppleDouble, or a raw resource
fork.

## Current restrictions

Each extension resource is a near-model segment and must fit below 32 KiB,
including its four-byte Segment Manager header. The complete jump table must
remain within signed 16-bit A5 displacement range.

Extension images may contain executable code and read-only constants. Every
retained relocation must be PC-relative and resolve within the same linked
segment. Import references satisfy this rule because the linker resolves them
to local A5 veneers before the ELF is validated.

The tool rejects writable globals, BSS, constructors, TLS, GOT/PLT state,
absolute references, and unresolved symbols in extension segments. Resident
functions and data remain in the permanently resident A4 image.

Function pointers to import veneers are valid only while the containing
extension segment remains loaded; exporting such pointers for long-lived use is
not yet unload/reload safe. Automatic compiler partitioning, segment-aware
writable data, unload-safe procedure descriptors, and a distinct far-model ABI
remain later milestones.
