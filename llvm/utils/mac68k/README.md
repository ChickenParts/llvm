# Classic 68K Macintosh support

This directory is a self-contained classic Mac OS path for LLVM's M68k backend.
LLVM keeps its normal ELF32 object model through compilation and static linking,
then serializes one movable runtime image into the `CODE` resources loaded by
the classic Segment Manager. The portable output is a MacBinary III `APPL` file.

This is deliberately **not** a Mach-O target. Classic 68K Mac OS does not load
Mach-O executables, while retaining ELF until the final packaging step keeps
LLD, LTO, `llvm-readobj`, and `llvm-objdump` useful.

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
- Clang's freestanding builtin C headers remain available alongside the
  clean-room Macintosh headers;
- structural verification of the MacBinary header, resource map, `CODE`
  resources, runtime header, and relocation table after every driver link;
- clean-room scalar/string types and a small set of manually bridged Toolbox
  traps (`SysBeep`, `DebugStr`, `Debugger`, and `ExitToShell`).

GOT/PLT code, TLS, exceptions, legacy `.ctors`/`.dtors`, multiple code segments,
and general Pascal callbacks are rejected or not yet exposed rather than being
silently approximated.

## Build an application

Assuming Clang and LLD were built with the experimental M68k target:

```sh
export MAC68K_CLANG="$PWD/build/bin/clang"
export PATH="$PWD/build/bin:$PATH"

llvm/utils/mac68k/mac68k-clang \
  llvm/utils/mac68k/examples/runtime.c \
  --mac68k-resource-fork Runtime.rsrc \
  --mac68k-emit-elf Runtime.elf \
  -o Runtime.bin
```

`Runtime.bin` is a MacBinary III container suitable for transport through a
modern filesystem without losing its resource fork. `Runtime.rsrc` is useful
for disk-image tooling, and `Runtime.elf` remains available for disassembly and
symbol inspection.

Set `SOURCE_DATE_EPOCH` for byte-for-byte reproducible output. The packer and
verifier use only Python's standard library.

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

1. Replace the wrapper with a native Clang `m68k-apple-classic` toolchain and a
   packaged sysroot while retaining the same ELF-to-resource pipeline.
2. Add an explicit classic Pascal calling convention and callback thunks.
3. Add far-model and multi-segment `CODE` generation with cross-segment jump
   table entries.
4. Grow clean-room Toolbox headers and libraries around tested trap glue.
5. Add compiler-rt coverage for 64-bit integer and soft-float operations, then a
   small libc/libc++ profile.
6. Launch generated applications in automated System 6 and System 7 emulator
   tests and on physical 68000 hardware.
