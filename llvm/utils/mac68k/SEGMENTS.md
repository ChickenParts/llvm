# Explicit near-model CODE segments

The multi-segment pipeline keeps LLVM's normal ELF32/M68k objects and archives
through compilation and static linking. A versioned manifest describes
separately linked, position-independent extension images. The classic Mac
linker frontend then generates A5 jump-table veneers, links the resident
`CODE 1` image, emits additional `CODE` resources, and rebuilds `CODE 0`.

This is a deliberately conservative near-model implementation. It removes the
requirement that every routine fit in `CODE 1` while preserving the existing
resident A4 data world and the ordinary M68k C stack ABI. It does not yet
automatically partition one program or implement the far model.

## Why generated veneers use `JMP`

Classic near-model intersegment calls enter the application jump table through
A5. A public veneer is called normally by generated C code, but the veneer
**tail-jumps** to the executable portion of the corresponding jump-table entry:

```asm
SegmentedAdd:
        jmp     42(%a5)
```

Using `JSR` in the veneer would push a second return address and move all
stack-passed C arguments. Tail-jumping preserves the caller's original return
address and argument layout while allowing `_LoadSeg` to load the destination
`CODE` resource on demand.

## Manifest

A JSON manifest defines each extension segment and its public entries:

```json
{
  "version": 1,
  "segments": [
    {
      "id": 2,
      "elf": "build/graphics-segment.elf",
      "exports": [
        {
          "name": "DrawScene",
          "symbol": "__mac68k_segment_2_DrawScene"
        },
        "MeasureScene"
      ]
    }
  ]
}
```

Segment IDs start at 2 because `CODE 1` is the resident main runtime image.
Segments are sorted by numeric ID, while export order within a segment is kept
exactly as written. This makes every segment's jump-table entries contiguous,
as required by the Segment Manager header.

A string export uses the same public and implementation symbol. The object form
lets the extension implementation use a private collision-free name.
`MacSegments.h` supplies the common naming pattern:

```c
#include <MacSegments.h>

int DrawScene(int mode);

int MAC68K_SEGMENT_IMPLEMENTATION(2, DrawScene)(int mode) {
  return mode + 1;
}
```

## Preferred build flow

Compile and link each extension image first:

```sh
clang --target=m68k-apple-classic \
  -c graphics.c -o graphics.o

llvm-mac68k-segment link segments.json \
  --segment 2 -- graphics.o
```

Then pass the manifest directly through the normal Clang link. The linker
frontend generates and assembles the resident veneers automatically, retains
the resident ELF/DWARF sidecar when requested, packages all `CODE` resources,
and runs the unified verifier:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-segment-manifest,$PWD/segments.json \
  -Wl,--mac68k-emit-elf,$PWD/Application.elf \
  main.c -o Application.bin

llvm-mac68k-verify Application.bin
```

`--mac68k-segment-manifest` is a final-application option. It is rejected with
`-r` or `--relocatable`, because a partial ELF link has no resource-fork
packaging stage.

The normal output controls continue to work for segmented links:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-segment-manifest,$PWD/segments.json \
  -Wl,--mac68k-format,applesingle \
  -Wl,--mac68k-resource-fork,$PWD/Application.rsrc \
  main.c -o Application.as
```

Imported menus, icons, dialogs, strings, and private resources are preserved.
MacBinary II/III, AppleSingle, and raw resource-fork outputs use the same
manifest pipeline.

## Low-level build flow

The individual stages remain exposed for debugging, alternative build systems,
and inspection.

Generate and assemble the resident A5 veneers:

```sh
llvm-mac68k-segment stubs segments.json -o segment-stubs.s
clang --target=m68k-unknown-elf -mcpu=M68000 \
  -c segment-stubs.s -o segment-stubs.o
```

Link an ordinary single-segment application containing those veneers:

```sh
clang --target=m68k-apple-classic \
  main.o segment-stubs.o -o Application.base.bin
```

Repack it with the extension images named by the manifest:

```sh
llvm-mac68k-segment pack \
  Application.base.bin segments.json \
  -o Application.bin

llvm-mac68k-segment verify Application.bin
```

The repacker preserves non-`CODE` resources, Finder name and creator metadata,
and the original single-file transport by default. `--format` can explicitly
select MacBinary II/III, AppleSingle, AppleDouble, or a raw resource fork.

## Current restrictions

Each extension resource is a near-model segment and must fit below 32 KiB,
including its four-byte Segment Manager header. The complete jump table must
remain within signed 16-bit A5 displacement range.

Extension images may contain executable code and read-only constants. Every
retained relocation must be PC-relative and resolve within the same segment.
The tool rejects writable globals, BSS, constructors, TLS, GOT/PLT state,
absolute references, unresolved imports, and cross-segment references. Calls
from the resident main image enter extension segments through generated
veneers; calls inside an extension segment may currently target only that same
segment.

The next stages are resident and cross-segment import veneers, segment-aware
constant/data placement, automatic compiler/linker partitioning,
unload/reload-safe address-taking, and a distinct far-model ABI for
substantially larger jump tables.
