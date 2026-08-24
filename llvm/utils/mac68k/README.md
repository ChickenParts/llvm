# Classic 68K Macintosh support

This directory provides an end-to-end classic Mac OS path for LLVM's M68k
backend. LLVM keeps normal big-endian ELF32/M68k objects and deterministic
archives through compilation and static linking, then serializes a movable
runtime image into the `CODE` resources loaded by the classic Segment Manager.

This is deliberately **not** a Mach-O target. Classic 68K Segment Manager
applications are resource-fork executables. Retaining ELF until the final
packaging step keeps LLD, LTO, `llvm-ar`, `llvm-readobj`, `llvm-nm`, and
`llvm-objdump` useful without putting an ELF parser on the old Macintosh.

See [FORMATS.md](FORMATS.md) for the object, executable, resource, container,
and compatibility-format boundary.

## Turnkey in-tree toolchain

A separate repository is not required. The compiler changes, driver, linker
frontend, startup/runtime sources, clean-room headers, resource-fork tools,
packager, verifier, tests, and install rules live together in this LLVM tree.
When Clang is configured with the M68k backend, a normal install includes the
classic Macintosh payload beneath Clang's resource directory and exposes:

```text
clang --target=m68k-apple-classic
mac68k-link
llvm-mac68k-pack
llvm-mac68k-verify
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

`ninja -C build install-mac68k-toolchain` is also available for component-only
installation under the configured prefix.

For source-tree development, `MAC68K_RUNTIME_DIR` can still point the build-tree
Clang at `llvm/utils/mac68k`. The source-side `mac68k-clang` wrapper remains a
compatibility and development frontend around the same ELF-to-resource
pipeline; it is not required by an installed native target.

The source, runtime, SDK, and host tools can all remain in the LLVM monorepo.
Only materials which cannot be redistributed as clean-room source—Macintosh ROM
images, System software, and any proprietary historical SDK—belong outside the
toolchain installation.

## Output representations

Normal Clang links emit one of four single-path representations. The installed
packer additionally emits AppleDouble pairs:

| Format | Native Clang option | Wrapper/packer option | Typical use |
|---|---|---|---|
| MacBinary III | default | `--mac68k-format macbinary` / `--format macbinary` | Default single-file transport through modern filesystems |
| MacBinary II | `-Wl,--mac68k-format,macbinary2` | `--mac68k-format macbinary2` / `--format macbinary2` | Older transfer tools and conservative System 6-era workflows |
| AppleSingle v2 | `-Wl,--mac68k-format,applesingle` | `--mac68k-format applesingle` / `--format applesingle` | Single-file fork and Finder metadata transport |
| Raw resource fork | `-Wl,--mac68k-format,resource-fork` | `--mac68k-format resource-fork` / `--format resource-fork` | Disk-image and resource-editing tools that accept a fork directly |
| AppleDouble v2 | use the installed packer | `--format appledouble` | Unix/NFS-style data file plus `._name` metadata header |

Examples:

```sh
# Native Clang to AppleSingle.
clang \
  --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c \
  -o Hello.as

# Native Clang to MacBinary II.
clang \
  --target=m68k-apple-classic \
  -Wl,--mac68k-format,macbinary2 \
  hello.c \
  -o Hello.bin

# Compatibility wrapper to a raw resource fork.
llvm/utils/mac68k/mac68k-clang \
  --mac68k-format resource-fork \
  hello.c \
  -o Hello.rsrc

# Repackage an inspectable linked ELF image as AppleDouble. This writes an
# empty resource-only data fork named Linked and a sibling ._Linked header.
llvm-mac68k-pack \
  --format appledouble \
  linked.elf \
  -o Linked
```

`llvm-mac68k-verify` auto-detects MacBinary II/III, AppleSingle, raw resource
forks, AppleDouble headers, and AppleDouble pairs. It reads the resource fork,
`CODE` resources, runtime header, and load-time rebase table back before a
normal driver link reports success.

Set `SOURCE_DATE_EPOCH` for byte-for-byte reproducible MacBinary, AppleSingle,
and AppleDouble metadata output.

## Application resources

Menus, icons, dialogs, strings, version records, and private resource types are
part of the application, not an afterthought. Repeatable resource-fork inputs
are merged with the linker-generated `CODE 0`, `CODE 1`, and `SIZE -1`
resources:

```sh
clang \
  --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-fork,Menus.rsrc \
  -Wl,--mac68k-input-resource-fork,Icons.rsrc \
  hello.c \
  -o Hello.bin

llvm-mac68k-pack \
  --input-resource-fork Menus.rsrc \
  --input-resource-fork Icons.rsrc \
  linked.elf \
  -o Hello.bin
```

Resource types, signed IDs, names, attributes, and payloads are preserved.
Duplicate keys and attempts to replace generated `CODE` or `SIZE` resources are
errors. This provides a binary resource-input path now; a clean-room
Rez-compatible source compiler remains a separate milestone.

## Objects and static libraries

Compile-only output is ordinary ELF32/M68k, and `llvm-ar` archives work without
a target-specific library container:

```sh
clang --target=m68k-apple-classic -c helper.c -o helper.o
llvm-ar rcsD libhelper.a helper.o
clang --target=m68k-apple-classic main.c libhelper.a -o Application.bin
```

Relocatable partial links remain ELF as well. Historical MPW object-library
import is an interoperability feature, not a prerequisite for an LLVM-native
turnkey toolchain.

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
  traps (`SysBeep`, `DebugStr`, `Debugger`, and `ExitToShell`);
- an initial classic Pascal ABI slice for fixed non-variadic scalar and pointer
  parameters up to 32 bits, with left-to-right argument order and callee pop.

GOT/PLT code, TLS, exceptions, legacy `.ctors`/`.dtors`, multiple code segments,
Pascal result slots and aggregates, and general callback thunking are rejected
or not yet exposed rather than being silently approximated.

## Inspectable intermediates

The wrapper and linker frontend can retain both useful intermediate forms:

```sh
llvm/utils/mac68k/mac68k-clang \
  --mac68k-resource-fork Runtime.rsrc \
  --mac68k-emit-elf Runtime.elf \
  runtime.c \
  -o Runtime.bin

llvm-readobj --sections --relocations --symbols Runtime.elf
llvm-objdump -d Runtime.elf
llvm-mac68k-verify Runtime.bin
```

The retained ELF is also the host-side debug/symbol sidecar for DWARF-aware
tools while the shipped application stays a normal classic Macintosh forked
file.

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

## Remaining turnkey work

The format chain required for LLVM-native source builds is present. The largest
remaining gaps are not additional object formats:

1. far-model and multi-segment `CODE` generation with cross-segment jump table
   entries;
2. a clean-room Rez-compatible resource compiler and decompiler;
3. complete Pascal result slots, aggregates, procedure pointers, callbacks, and
   Toolbox ABI bridges;
4. broader clean-room Toolbox headers and libraries around tested trap glue;
5. compiler-rt coverage for 64-bit integer and soft-float operations, then a
   small libc/libc++ profile;
6. HFS deployment images and automated System 6/System 7 launch tests;
7. code-resource output profiles such as `DRVR`, `INIT`, definition procedures,
   and HyperCard externals;
8. optional MPW-object import, BinHex transport, and MacsBug symbol export;
9. a distinct later CFM-68K/PEF target rather than mixing that loader and ABI
   into the Segment Manager target;
10. a native C++ replacement for the installed Python linker/packager/verifier
    so the final installed toolchain has no non-LLVM runtime dependency.
