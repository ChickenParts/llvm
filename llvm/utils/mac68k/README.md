# Classic 68K Macintosh support

This directory provides an end-to-end classic Mac OS path for LLVM's M68k
backend. LLVM keeps normal big-endian ELF32/M68k objects through compilation and
static linking, then serializes one movable runtime image into the `CODE`
resources loaded by the classic Segment Manager.

This is deliberately **not** a Mach-O target. Classic 68K Mac OS does not load
Mach-O executables, while retaining ELF until the final packaging step keeps
LLD, LTO, `llvm-readobj`, `llvm-nm`, and `llvm-objdump` useful.

## Native Clang target

The in-tree driver recognizes `m68k-apple-classic` and supplies the current
runtime ABI defaults, headers, linker frontend, and packager:

```sh
export MAC68K_RUNTIME_DIR="$PWD/llvm/utils/mac68k"
export PATH="$PWD/build/bin:$PATH"

build/bin/clang \
  --target=m68k-apple-classic \
  hello.c \
  -o Hello.bin
```

The source-side `mac68k-clang` command remains available as a compatibility and
development wrapper around the same ELF-to-resource pipeline.

## Output containers

A final link can emit any of three representations:

| Format | Native Clang option | Wrapper/packer option | Typical use |
|---|---|---|---|
| MacBinary III | default | `--mac68k-format macbinary` / `--format macbinary` | Transport through ordinary modern filesystems |
| AppleSingle v2 | `-Wl,--mac68k-format,applesingle` | `--mac68k-format applesingle` / `--format applesingle` | Standards-based single-file fork and Finder metadata transport |
| Raw resource fork | `-Wl,--mac68k-format,resource-fork` | `--mac68k-format resource-fork` / `--format resource-fork` | Disk-image and resource-editing tools that accept a fork directly |

Examples:

```sh
# Native Clang to AppleSingle.
build/bin/clang \
  --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c \
  -o Hello.as

# Compatibility wrapper to a raw resource fork.
llvm/utils/mac68k/mac68k-clang \
  --mac68k-format resource-fork \
  hello.c \
  -o Hello.rsrc

# Repackage an inspectable linked ELF image.
llvm/utils/mac68k/llvm-mac68k-pack \
  --format applesingle \
  linked.elf \
  -o Linked.as
```

`llvm-mac68k-verify` auto-detects all three formats and reads the resource fork,
`CODE` resources, runtime header, and load-time rebase table back before a
normal driver link reports success.

Set `SOURCE_DATE_EPOCH` for byte-for-byte reproducible MacBinary and AppleSingle
output.

## Current runtime contract

The current slice is mechanically checked and intentionally bounded:

- one movable near-model `CODE 1` segment, at most 32 KiB including its segment
  header, runtime header, image, and rebase table;
- one `CODE 0` jump-table entry that loads segment 1 and enters `_start`;
- `CODE 1` is marked preloaded and locked, making the A4-based image/data world
  permanently resident for the lifetime of the application;
- text, read-only data, initialized data, zero-initialized data, and
  `.preinit_array`/`.init_array`/`.fini_array` in one ELF output section;
- load-time rebasing of internal `R_68K_32` references retained by LLD's
  `--emit-relocs`; PC-relative references need no runtime work;
- A4 reserved as the image base and A5 preserved as the Segment Manager
  application world;
- a freestanding helper runtime providing 32-bit multiply/divide/remainder and
  the core memory/string routines needed by ordinary C;
- single-process Itanium C++ ABI support for global and function-local static
  construction/destruction (`__cxa_atexit`, finalization, and guard variables);
- Clang's freestanding builtin C headers alongside the clean-room Macintosh
  headers;
- clean-room scalar/string types and a small set of manually bridged Toolbox
  traps (`SysBeep`, `DebugStr`, `Debugger`, and `ExitToShell`).

GOT/PLT code, TLS, exceptions, legacy `.ctors`/`.dtors`, multiple code segments,
and general Pascal callbacks are rejected or not yet exposed rather than being
silently approximated.

## Inspectable intermediates

The wrapper and linker frontend can retain both useful intermediate forms:

```sh
llvm/utils/mac68k/mac68k-clang \
  --mac68k-resource-fork Runtime.rsrc \
  --mac68k-emit-elf Runtime.elf \
  runtime.c \
  -o Runtime.bin

build/bin/llvm-readobj --sections --relocations --symbols Runtime.elf
build/bin/llvm-objdump -d Runtime.elf
llvm/utils/mac68k/llvm-mac68k-verify Runtime.bin
```

## Runtime image format

The `CODE 1` segment payload consists of:

1. a fixed big-endian header (`M68K`, version, image size, table offset, count),
2. the ELF-linked image whose VMA starts at zero, and
3. a sorted table of 16-bit offsets identifying internal absolute longwords.

At launch, `_start` locates the ELF image using a PC-relative reference, keeps
that address in A4, adds A4 to every recorded longword, clears BSS, runs
initializers, calls `main(void)`, runs finalizers, and invokes `_ExitToShell`.
The table records locations, not symbol names, so no ELF parser exists on the
classic machine.

## Why static non-PIC ELF?

The M68000 small code model already emits PC-relative control flow. Generic ELF
PIC introduces a GOT that is unrelated to the classic Mac A5 world. The driver
therefore uses static non-PIC code, reserves A4/A5, hides symbols, retains static
relocations, and converts only internal 32-bit absolute references into the
small load-time rebase table.

## Next compiler-facing milestones

1. Add an explicit classic Pascal calling convention and callback thunks.
2. Add far-model and multi-segment `CODE` generation with cross-segment jump
   table entries.
3. Grow clean-room Toolbox headers and libraries around tested trap glue.
4. Add compiler-rt coverage for 64-bit integer and soft-float operations, then a
   small libc/libc++ profile.
5. Launch generated applications in automated System 6 and System 7 emulator
   tests and on physical 68000 hardware.
