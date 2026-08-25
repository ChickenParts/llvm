# Classic Macintosh driver tools

## Native `m68k-apple-classic` target

Clang recognizes `m68k-apple-classic` as the native spelling for the current
classic Macintosh 68000 ABI:

```sh
clang --target=m68k-apple-classic hello.c -o Hello.bin
```

Compile-only output is normal big-endian ELF32/M68k. Final links invoke the
bundled `mac68k-link` frontend, which links an inspectable ELF staging image,
constructs the classic resource fork, emits the requested transport container,
and reads the result back through the structural verifier.

The target defaults are:

- M68000 and the small code model;
- freestanding static non-PIC code;
- A4 reserved for the resident image/data world;
- A5 reserved for the Macintosh application world and jump table;
- function/data sections with LLD garbage collection;
- hidden visibility and no implicit unwind or exception metadata.

A normal CMake installation places the runtime, startup objects, linker scripts,
headers, and host tools beneath Clang's versioned resource directory. Installed
Clang therefore discovers the target payload without a separate SDK repository
or `MAC68K_RUNTIME_DIR`.

## Final-link controls

Single-path output selection is passed through ordinary `-Wl` arguments:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,macbinary2 \
  hello.c -o Hello-II.bin

clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c -o Hello.as

clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,binhex \
  hello.c -o Hello.hqx

clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,resource-fork \
  hello.c -o Hello.rsrc
```

MacBinary III is the default. AppleDouble is intentionally a standalone packer
output because it writes a data path and a sibling `._name` header rather than
one linker output path.

Application resources are repeatable final-link inputs. Source and prebuilt
forks may be mixed:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-source,Menus.r \
  -Wl,--mac68k-input-resource-source,Strings.r \
  -Wl,--mac68k-input-resource-fork,Icons.rsrc \
  hello.c -o Hello.bin
```

Resource type, signed ID, name, attributes, and payload are preserved. Duplicate
keys and attempts to replace generated `CODE` or `SIZE` resources are errors.

Useful output controls include:

```text
--mac68k-name NAME
--mac68k-creator FOURCC
--mac68k-format {macbinary,macbinary2,applesingle,binhex,resource-fork}
--mac68k-input-resource-source PATH (repeatable; compile raw-data source)
--mac68k-input-resource-fork PATH   (repeatable; merge a raw fork)
--mac68k-resource-fork PATH         (retain the final raw resource fork)
--mac68k-emit-elf PATH              (retain the resident ELF/DWARF sidecar)
--mac68k-segment-manifest PATH      (enable explicit near-model CODE segments)
--mac68k-preferred-size BYTES
--mac68k-minimum-size BYTES
--mac68k-size-flags INTEGER
--mac68k-no-verify
--mac68k-print-commands
```

`--mac68k-segment-manifest` and
`--mac68k-input-resource-source` are incompatible with `-r` and
`--relocatable`, because an ELF partial link has no classic resource-packaging
stage.

## Explicit near-model CODE segments

A segment manifest adds separately linked extension `CODE` resources while
keeping ordinary C call syntax and the resident A4 data world:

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

Build the extension image, then perform a normal Clang final link:

```sh
clang --target=m68k-apple-classic \
  -c segmented-extension.c -o extension.o

llvm-mac68k-segment link segments.json \
  --segment 2 -- extension.o

clang --target=m68k-apple-classic \
  -Wl,--mac68k-segment-manifest,$PWD/segments.json \
  -Wl,--mac68k-emit-elf,$PWD/Application.elf \
  segmented-main.c -o Application.bin
```

The toolchain supports resident-to-extension, extension-to-resident, and
extension-to-extension calls. It generates A5-relative tail veneers, retains
resident symbols named by `resident_exports`, resolves resident routine offsets
from the linked ELF, and keeps every segment's jump-table entries contiguous.

See `SEGMENTS.md` for the complete manifest contract and current restrictions.

## Objects, archives, and relocatable links

```sh
clang --target=m68k-apple-classic -c helper.c -o helper.o
llvm-ar rcsD libhelper.a helper.o
clang --target=m68k-apple-classic main.c libhelper.a -o Application.bin

mac68k-link -r one.o two.o -o combined.o
```

Objects and partial links remain ELF. Static libraries are deterministic Unix
archives and may contain ELF objects or LLVM bitcode. Historical MPW object
compatibility is an optional importer rather than the target's primary format.

## `mac68k-link`

`mac68k-link` is the linker-compatible final-link frontend used by native Clang.
It accepts ELF objects, `llvm-ar` archives, GNU-style linker inputs, response
files, resource source, resource forks, and an optional segment manifest. It
selects or builds the bundled runtime, invokes LLD, packages the result, and
verifies the emitted application.

```sh
mac68k-link \
  --mac68k-input-resource-source Resources.r \
  --mac68k-name Hello -o Hello.bin -- hello.o

mac68k-link \
  --mac68k-format binhex \
  --mac68k-name Hello -o Hello.hqx -- hello.o

mac68k-link \
  --mac68k-segment-manifest segments.json \
  --mac68k-emit-elf Hello.elf \
  -o Hello.bin -- main.o
```

Tool overrides:

```text
--mac68k-clang PATH
--mac68k-ld-lld PATH
--mac68k-runtime-dir PATH
MAC68K_CLANG
MAC68K_LD_LLD
MAC68K_RUNTIME_DIR
```

## `llvm-mac68k-rez`

The clean-room resource compiler provides a deterministic, lossless raw-data
language for arbitrary classic resources:

```sh
llvm-mac68k-rez compile Resources.r More.r -o Resources.rsrc
llvm-mac68k-rez decompile Resources.rsrc -o Resources.canonical.r
```

The compiler preserves all payload bytes, signed IDs, names, and resource
attribute bits. See `RESOURCES.md` for syntax, escaping, comments, canonical
output, and the boundary between the raw-data layer and future typed templates.

## `llvm-mac68k-segment`

The segment tool exposes the individual multi-`CODE` stages:

```sh
# Generate resident veneers for extension exports.
llvm-mac68k-segment stubs segments.json -o resident-stubs.s

# Generate one extension's local import veneers.
llvm-mac68k-segment imports segments.json \
  --segment 2 -o code2-imports.s

# Assemble import veneers, link, and validate one extension ELF.
llvm-mac68k-segment link segments.json \
  --segment 2 -- extension.o

# Repack a retained single-segment application as BinHex.
llvm-mac68k-segment pack \
  Base.bin segments.json \
  --resident-elf Base.elf \
  --format binhex \
  -o Application.hqx

llvm-mac68k-segment verify Application.hqx
```

The normal Clang final link is preferred. Low-level `pack` can resolve
`resident_exports` when supplied the exact retained resident ELF; the repacker
checks its image bytes, entry point, and rebase set against packaged `CODE 0`
and `CODE 1` before trusting symbol offsets.

## `llvm-mac68k-pack` and `llvm-mac68k-verify`

The standalone packer converts a linked resident ELF into a classic application
representation:

```sh
llvm-mac68k-pack --format macbinary linked.elf -o App.bin
llvm-mac68k-pack --format macbinary2 linked.elf -o App-II.bin
llvm-mac68k-pack --format applesingle linked.elf -o App.as
llvm-mac68k-pack --format binhex linked.elf -o App.hqx
llvm-mac68k-pack --format resource-fork linked.elf -o App.rsrc
llvm-mac68k-pack --format appledouble linked.elf -o App
```

The verifier auto-detects MacBinary II/III, AppleSingle, BinHex 4.0, raw
resource forks, AppleDouble headers, AppleDouble pairs, and both single- and
multi-segment applications:

```sh
llvm-mac68k-verify App.bin
llvm-mac68k-verify App.as
llvm-mac68k-verify App.hqx
llvm-mac68k-verify App
llvm-mac68k-verify ._App
```
