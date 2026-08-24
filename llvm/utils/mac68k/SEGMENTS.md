# Explicit near-model CODE segments

The initial multi-segment pipeline keeps LLVM's normal ELF32/M68k objects and
archives. It adds a manifest-driven final packaging step that turns separately
linked, position-independent extension images into additional classic
Macintosh `CODE` resources and rebuilds the application's `CODE 0` jump table.

This is a deliberately conservative first slice. It removes the requirement
that every routine fit in `CODE 1`, while keeping the existing resident A4 data
world and the ordinary M68k C call ABI. It does not yet automatically partition
one program or implement the far model.

## Why the generated veneers use `JMP`

Classic near-model intersegment calls enter the application jump table through
A5. Each public veneer is called normally by generated C code, but the veneer
**tail-jumps** to the corresponding jump-table instruction:

```asm
SegmentedAdd:
        jmp     42(%a5)
```

Using `JSR` in the veneer would push a second return address and move all
stack-passed C arguments. Tail-jumping preserves the caller's original return
address and argument layout while allowing `_LoadSeg` to load the destination
`CODE` resource on demand.

## Manifest

A versioned JSON file defines each extension segment and its public entries:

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
Manifest order determines entry order within a segment; segments are emitted in
numeric ID order so all entries for one segment are contiguous.

A string export uses the same public and implementation symbol. The object form
lets the separately linked implementation keep a private, collision-free name.
`MacSegments.h` provides a naming helper:

```c
#include <MacSegments.h>

int DrawScene(int mode);

int MAC68K_SEGMENT_IMPLEMENTATION(2, DrawScene)(int mode) {
  return mode + 1;
}
```

## Build flow

Compile the main program and each extension implementation with the installed
classic target. Extension segments must currently be self-contained pure code:

```sh
clang --target=m68k-apple-classic -c main.c -o main.o
clang --target=m68k-apple-classic -c graphics.c -o graphics.o
```

Generate and assemble the resident A5 veneers:

```sh
llvm-mac68k-segment stubs segments.json -o segment-stubs.s
clang --target=m68k-unknown-elf -mcpu=M68000 \
  -c segment-stubs.s -o segment-stubs.o
```

Link and validate the extension image named by the manifest:

```sh
llvm-mac68k-segment link segments.json \
  --segment 2 -- graphics.o
```

Link the ordinary single-segment application with the veneers. Retain the
unsegmented result because it is the input to the segment packer:

```sh
clang --target=m68k-apple-classic \
  main.o segment-stubs.o -o Application.base.bin
```

Add all manifest segments and rebuild the `CODE 0` jump table:

```sh
llvm-mac68k-segment pack \
  Application.base.bin segments.json \
  -o Application.bin

llvm-mac68k-segment verify Application.bin
```

The pack step preserves non-`CODE` application resources, Finder name and
creator metadata, and the original single-file transport format by default.
`--format` can select MacBinary II/III, AppleSingle, AppleDouble, or a raw
resource fork.

## Current restrictions

Each extension `CODE` resource is a near-model segment and must fit below 32
KiB including its four-byte Segment Manager header. The jump table must remain
within signed 16-bit A5 displacement range.

Extension images may contain executable code and read-only constants. Every
retained relocation must be PC-relative and resolve inside the same segment.
The tool rejects writable globals, BSS, constructors, TLS, GOT/PLT state,
absolute references, unresolved imports, and cross-segment references. Calls
from the resident main image enter segments through generated veneers; calls
inside one extension segment may target only that segment.

The next stages are automatic compiler/linker partitioning, cross-segment import
thunks, segment-aware constant/data placement, unload/reload-safe address-taking,
and a distinct far-model ABI for substantially larger jump tables.
