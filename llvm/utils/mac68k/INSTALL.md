# Installing the classic Mac 68K toolchain

The classic target is part of this LLVM tree. A separate SDK repository or
post-install bundle is not required.

## Normal LLVM/Clang install

Configure Clang and LLD with the experimental M68k backend, build the tools, and
run the ordinary CMake installation:

```sh
cmake -G Ninja -S llvm -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_ENABLE_PROJECTS='clang;lld' \
  -DLLVM_TARGETS_TO_BUILD='X86' \
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD='M68k'

ninja -C build clang ld.lld llvm-ar mac68k-toolchain
cmake --install build --prefix "$HOME/.local"
```

For a component-only install under the configured prefix:

```sh
ninja -C build install-mac68k-toolchain
```

Or select the component explicitly at install time:

```sh
cmake --install build \
  --prefix "$HOME/.local" \
  --component mac68k-toolchain
```

When M68k is enabled, the installation includes the runtime, linker script,
clean-room headers, resource-fork parser/merger, MacBinary, AppleSingle, and
AppleDouble serializers, linker frontend, packager, verifier, and documentation
beneath Clang's versioned resource directory. Relocatable command-line entry
points are installed in `bin`:

```text
mac68k-link
llvm-mac68k-pack
llvm-mac68k-verify
```

The installed Clang discovers its adjacent classic Macintosh payload without
`MAC68K_RUNTIME_DIR`:

```sh
export PATH="$HOME/.local/bin:$PATH"
clang --target=m68k-apple-classic hello.c -o Hello.bin
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c -o Hello.as
```

AppleDouble is a paired-file packer output:

```sh
llvm-mac68k-pack --format appledouble linked.elf -o Hello
# Produces Hello and ._Hello.
llvm-mac68k-verify Hello
```

## Host dependencies

The installed target currently requires Python 3 at application link and
packaging time. Clang, LLD, runtime objects, headers, scripts, and serializers
are installed together; Python is the only host runtime not supplied by LLVM.
Replacing the Python linker/packer/verifier with native C++ tools is a planned
turnkey-completion step.

## Resource inputs

Repeat resource-fork options to add menus, icons, dialogs, strings, and other
application resources:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-fork,Menus.rsrc \
  -Wl,--mac68k-input-resource-fork,Icons.rsrc \
  hello.c -o Hello.bin
```

The linker rejects any input that collides with generated `CODE 0`, `CODE 1`,
or `SIZE -1` resources.

## Source-tree development

A build-tree Clang does not normally have the runtime installed beside its
resource directory. Point it at the source payload while iterating:

```sh
export MAC68K_RUNTIME_DIR="$PWD/llvm/utils/mac68k"
export PATH="$PWD/build/bin:$PATH"
build/bin/clang --target=m68k-apple-classic hello.c -o Hello.bin
```

## Compatibility installer

`install.sh` remains useful for installing only the source-side helpers against
an existing Clang/LLD build:

```sh
sh llvm/utils/mac68k/install.sh "$HOME/.local"
export MAC68K_CLANG="$PWD/build/bin/clang"
export MAC68K_LD_LLD="$PWD/build/bin/ld.lld"
export PATH="$PWD/build/bin:$HOME/.local/bin:$PATH"
```

It provides:

```text
mac68k-clang
mac68k-link
llvm-mac68k-pack
llvm-mac68k-verify
```

The compatibility wrapper exposes the same single-file output and resource
controls without `-Wl`:

```sh
mac68k-clang hello.c -o Hello.bin
mac68k-clang --mac68k-format applesingle hello.c -o Hello.as
mac68k-clang --mac68k-format resource-fork hello.c -o Hello.rsrc
mac68k-clang \
  --mac68k-input-resource-fork Menus.rsrc \
  hello.c -o HelloWithMenus.bin
```

`mac68k-link` exposes the final-link pipeline to other build systems:

```sh
mac68k-clang -c hello.c -o hello.o
mac68k-link --mac68k-name Hello -o Hello.bin -- hello.o
```

Successful links are read back through `llvm-mac68k-verify`, which auto-detects
MacBinary II/III, AppleSingle v2, raw resource forks, AppleDouble headers, and
AppleDouble pairs.

The installation contains only clean-room material from this tree. It does not
install Apple SDK headers, ROMs, system software, or Retro68 components.
