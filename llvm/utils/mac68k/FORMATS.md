# Classic Macintosh format strategy

The classic Macintosh target deliberately uses different formats at different
stages of the toolchain. No single historical file format is suitable for every
stage, and forcing the compiler to emit a legacy object format would discard a
large amount of LLVM infrastructure for no runtime benefit.

## Required, implemented formats

### LLVM IR and bitcode

Clang, LTO, optimizers, and LLVM tooling continue to use normal LLVM IR and
bitcode. Nothing classic-Mac-specific is needed here.

### Big-endian ELF32/M68k relocatable objects

Compilation emits standard ELF32/M68k `ET_REL` objects. Relocatable partial
links also remain ELF. This gives the target normal support from `llvm-ar`,
`llvm-nm`, `llvm-objdump`, `llvm-readobj`, LTO, CMake, Ninja, and other modern
build systems.

Static libraries are deterministic Unix archives containing those ELF objects.
There is no need for a second archive format in an LLVM-native project.

### Linked ELF staging image and debug sidecar

LLD produces an ELF32/M68k `ET_EXEC` staging image whose VMA starts at zero.
Static relocation records are retained. The packager extracts the one movable
runtime image and converts internal absolute longwords into the compact
load-time rebase table used by the startup code.

The classic Macintosh never sees or parses this ELF file. It is an inspectable
link product for the host toolchain, and it is also the natural sidecar for
symbols and DWARF while the shipped application remains a normal forked classic
Mac file. `--mac68k-emit-elf` retains it.

### Classic resource fork

The native final executable is a resource fork containing at least:

- `CODE 0`, the Segment Manager sizing header and jump table;
- `CODE 1`, the movable executable image and relocation metadata;
- `SIZE -1`, the application partition request.

Application resources such as `MENU`, `DLOG`, `DITL`, `STR#`, `ICN#`, `icl8`,
and arbitrary private types can be merged from repeatable input resource forks.
Names, resource attributes, IDs, types, and payloads are preserved. Collisions
with generated `CODE` and `SIZE` resources are rejected.

### Transport containers

The same resource fork can currently be emitted as:

- MacBinary III, the default single-file transport;
- MacBinary II, available explicitly for older transfer tools;
- AppleSingle version 2;
- a raw resource fork.

These are transport or filesystem representations, not alternative compiler
object formats.

## Useful additions that are not compiler blockers

### AppleDouble

AppleDouble keeps the data fork as an ordinary file and stores Finder metadata
and the resource fork in a companion header file. It is useful for Unix/NFS and
`._name` workflows. The current applications have an empty data fork, for which
AppleSingle or MacBinary is the cleaner one-file representation; AppleDouble is
therefore a deployment convenience rather than a compiler prerequisite.

### BinHex 4.0

BinHex is a text transfer encoding. It remains useful for period-authentic
exchange and a few vintage tools, but it should be implemented as a converter
around the final forked file, not as a linker output model.

### HFS and disk-image output

An HFS volume or Disk Copy image is valuable for booting an emulator and moving
an application onto old media. It is a deployment artifact above the compiler
and linker. A future image tool can place the generated forked file into HFS
without changing any code-generation decisions.

### MPW object and library import

MPW object-module compatibility would permit linking selected historical
prebuilt libraries. It is not required for source builds, and it should be an
importer or converter into ELF rather than the primary LLVM object format.
Historical object libraries may also encode ABI assumptions that require more
than syntactic conversion.

### MacsBug and MPW symbol exports

The retained ELF file already provides complete host-side symbols and DWARF.
MacsBug/MPW symbol resources or `.SYM`-style output would improve debugging on a
real classic system, but they are a symbol-export feature rather than an object
or executable format required to build and launch an application.

### PEF / CFM-68K

Preferred Executable Format belongs to the later Code Fragment Manager model.
It is useful for a separate System 7+/Mac OS 8/9 CFM-68K target, shared
libraries, and Mixed Mode interoperability. It is not the executable format for
the current 68000 Segment Manager target and should not be mixed into this ABI.

### Mach-O

Mach-O is not a classic 68K Segment Manager executable format. Adding it would
only replace a well-supported host-side ELF intermediate and would not remove
the need to build `CODE` resources.

## Larger completeness gaps that are not new file formats

The most important remaining work is semantic rather than another container:

1. far-model and multi-segment `CODE` generation;
2. a clean-room Rez-compatible resource compiler and decompiler;
3. broader Toolbox headers and trap glue;
4. compiler-rt coverage, a small libc, and a usable libc++ profile;
5. Pascal result slots, aggregates, callbacks, and complete Toolbox ABI
   bridging;
6. automated System 6/System 7 launch tests and HFS deployment tooling;
7. optional MPW-object, AppleDouble, BinHex, MacsBug-symbol, and CFM-68K
   compatibility layers.
