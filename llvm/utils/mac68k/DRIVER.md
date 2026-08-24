# Classic Macintosh driver tools

## Native `m68k-apple-classic` target

Clang recognizes `m68k-apple-classic` as the native spelling for the current
classic Macintosh 68000 ABI slice:

```sh
clang --target=m68k-apple-classic hello.c -o Hello.bin
```

The target compiles normal ELF32/M68k objects, reserves A4 for the movable
runtime image and A5 for the Macintosh application world, invokes the bundled
`mac68k-link` frontend, packages the linked image, and verifies the result.
A normal CMake install places the complete payload in Clang's resource
directory, so an installed Clang does not need an environment variable or a
second repository.

Single-file container selection is passed to the linker frontend through
ordinary `-Wl` arguments:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,macbinary2 \
  hello.c -o Hello-II.bin

clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c -o Hello.as

clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,resource-fork \
  hello.c -o Hello.rsrc
```

MacBinary III remains the default; MacBinary II is an explicit compatibility
choice for older transfer tools. AppleDouble is available from the installed
packer because it intentionally creates two filesystem paths rather than one
linker output.

Resource forks can be merged at the same final-link boundary:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-fork,Menus.rsrc \
  -Wl,--mac68k-input-resource-fork,Icons.rsrc \
  hello.c -o Hello.bin
```

The option is repeatable. Imported names, attributes, types, signed IDs, and
payloads are preserved. Collisions are diagnosed, including attempts to replace
the generated `CODE` or `SIZE` resources.

## Objects and archives

Compile-only modes produce ordinary big-endian ELF32/M68k:

```sh
clang --target=m68k-apple-classic -c helper.c -o helper.o
clang --target=m68k-apple-classic -S helper.c -o helper.s
```

Static libraries are deterministic `llvm-ar` archives containing those ELF
objects:

```sh
llvm-ar rcsD libhelper.a helper.o
clang --target=m68k-apple-classic main.c libhelper.a -o Application.bin
```

Relocatable partial links remain ELF. The historical MPW object format is not
required for LLVM-native projects; a future importer can provide binary-library
interoperability without replacing the primary object format.

## `mac68k-clang`

`mac68k-clang` is the source-side compatibility and development wrapper for the
same ABI and ELF-to-resource pipeline:

```sh
mac68k-clang hello.c -o Hello.bin
mac68k-clang --mac68k-format macbinary2 hello.c -o Hello-II.bin
mac68k-clang --mac68k-format applesingle hello.c -o Hello.as
mac68k-clang --mac68k-format resource-fork hello.c -o Hello.rsrc
mac68k-clang --mac68k-input-resource-fork Menus.rsrc hello.c -o Hello.bin
```

The native target and wrapper supply these ABI defaults:

- `m68k-apple-classic-elf`, `M68000`, and the small code model;
- freestanding, static, non-PIC code with builtins disabled;
- function/data sections and LLD garbage collection;
- A4 reserved for the runtime image base and A5 reserved for the Macintosh
  application world;
- hidden visibility and no implicit unwind or exception metadata;
- clean-room headers, `crt0.s`, compiler/memory helpers, `mac68k.ld`, LLD, the
  resource merger and serializer, and the structural verifier.

Namespaced wrapper output controls:

```text
--mac68k-name NAME
--mac68k-creator FOURCC
--mac68k-format {macbinary,macbinary2,applesingle,resource-fork}
--mac68k-input-resource-fork PATH   (repeatable input)
--mac68k-resource-fork PATH         (final merged fork output)
--mac68k-emit-elf PATH
--mac68k-preferred-size BYTES
--mac68k-minimum-size BYTES
--mac68k-size-flags INTEGER
--mac68k-no-verify
--mac68k-print-commands
--mac68k-help
```

## `mac68k-link`

`mac68k-link` is the linker-compatible half of the pipeline. It accepts
ELF32/M68k objects, `llvm-ar` archives, and GNU-style linker arguments, compiles
or selects the bundled runtime, invokes `ld.lld`, packages the retained
relocation image, merges application resources, and verifies the resulting
application. The native Clang target invokes this command rather than teaching
the generic ELF linker about resource forks.

```sh
clang --target=m68k-apple-classic -c hello.c -o hello.o
mac68k-link --mac68k-name Hello -o Hello.bin -- hello.o
mac68k-link --mac68k-format macbinary2 -o Hello-II.bin -- hello.o
mac68k-link --mac68k-format applesingle -o Hello.as -- hello.o
mac68k-link \
  --mac68k-input-resource-fork Menus.rsrc \
  -o Hello.bin -- hello.o
```

Relocatable links are passed directly through to LLD:

```sh
mac68k-link -r one.o two.o -o combined.o
```

The linker frontend accepts the common single-file output controls under their
`--mac68k-*` names. Its tool and runtime overrides are:

```text
--mac68k-clang PATH
--mac68k-ld-lld PATH
--mac68k-runtime-dir PATH
MAC68K_CLANG
MAC68K_LD_LLD
MAC68K_RUNTIME_DIR
```

## `llvm-mac68k-pack` and `llvm-mac68k-verify`

The packer converts a linked ELF intermediate into a chosen transport or
filesystem representation:

```sh
llvm-mac68k-pack --format macbinary linked.elf -o App.bin
llvm-mac68k-pack --format macbinary2 linked.elf -o App-II.bin
llvm-mac68k-pack --format applesingle linked.elf -o App.as
llvm-mac68k-pack --format resource-fork linked.elf -o App.rsrc

# Writes an empty resource-only data fork named App and an AppleDouble
# metadata/resource header named ._App beside it.
llvm-mac68k-pack --format appledouble linked.elf -o App

llvm-mac68k-pack \
  --input-resource-fork Menus.rsrc \
  --input-resource-fork Icons.rsrc \
  linked.elf -o App.bin
```

The verifier auto-detects MacBinary II/III, AppleSingle, raw resource forks,
AppleDouble header files, and AppleDouble pairs when given their ordinary data
path:

```sh
llvm-mac68k-verify App.bin
llvm-mac68k-verify App-II.bin
llvm-mac68k-verify App.as
llvm-mac68k-verify App.rsrc
llvm-mac68k-verify App
llvm-mac68k-verify ._App
```

`--mac68k-resource-fork PATH` or packer's `--resource-fork PATH` retains the
final merged raw fork. `--mac68k-emit-elf PATH` retains the linked ELF staging
image as the host-side symbols/DWARF sidecar. `--mac68k-no-verify` is intended
only for packager debugging; normal links fail if the generated container,
resources, runtime header, or rebase table cannot be read back.

The wrapper compiles each source with Clang, then invokes LLD directly with
`-m m68kelf`; it does not depend on the host GCC linker driver. Object and archive
inputs retain their order, including `-L`, `-l`, `-Wl,` and `-Xlinker` arguments.
Response files are diagnosed as unsupported.

## Turnkey dependency boundary

All target-specific source, headers, runtime objects, link scripts, packagers,
verifiers, tests, and installation rules are in this LLVM tree. The remaining
host dependency is Python 3: the native Clang link job currently invokes the
installed Python linker/packaging frontend. A complete native C++ port of those
host tools is the final step needed for a toolchain whose installed runtime
dependency set is only LLVM/Clang/LLD itself.

Until that port lands, `ld.lld` and Python 3 must be discoverable beside the
selected Clang or through `PATH`.
