# Installing the classic Mac 68K toolchain

The classic target is part of this LLVM tree. A separate SDK repository or
post-install bundle is not required.

## Normal LLVM/Clang installation

Configure Clang and LLD with the experimental M68k backend, build the target
payload, and use the ordinary CMake installation:

```sh
cmake -G Ninja -S llvm -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_ENABLE_PROJECTS='clang;lld' \
  -DLLVM_TARGETS_TO_BUILD='X86' \
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD='M68k'

ninja -C build clang ld.lld llvm-ar mac68k-toolchain
cmake --install build --prefix "$HOME/.local"
```

Component-only installation is also available:

```sh
ninja -C build install-mac68k-toolchain

# Or:
cmake --install build \
  --prefix "$HOME/.local" \
  --component mac68k-toolchain
```

The installed component includes:

- `crt0.o`, `runtime.o`, `cxxabi.o`, `softfloat.o`, and `softdouble.o`, plus
  linker scripts and auditable runtime sources;
- clean-room Macintosh headers;
- deterministic resource-source compilation plus resource-fork parsing and
  merging;
- MacBinary II/III, AppleSingle, AppleDouble, and BinHex 4.0 serializers;
- the native Clang final-link frontend;
- the segment builder/repacker;
- packers, unified verification, and documentation.

Relocatable command-line entry points are installed in `bin`:

```text
mac68k-link
llvm-mac68k-pack
llvm-mac68k-rez
llvm-mac68k-verify
llvm-mac68k-segment
```

The installed Clang discovers the adjacent target payload without
`MAC68K_RUNTIME_DIR`:

```sh
export PATH="$HOME/.local/bin:$PATH"
clang --target=m68k-apple-classic hello.c -o Hello.bin
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c -o Hello.as
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,binhex \
  hello.c -o Hello.hqx
```

## Explicit multi-CODE applications

Create a manifest, link each extension image, and pass the manifest through the
normal final link:

```sh
clang --target=m68k-apple-classic \
  -c segmented-extension.c -o extension.o

llvm-mac68k-segment link segments.json \
  --segment 2 -- extension.o

clang --target=m68k-apple-classic \
  -Wl,--mac68k-segment-manifest,$PWD/segments.json \
  -Wl,--mac68k-emit-elf,$PWD/Application.elf \
  segmented-main.c -o Application.bin

llvm-mac68k-verify Application.bin
```

The segment tool automatically assembles local import veneers while linking an
extension. The final Clang link generates resident veneers, retains and resolves
`resident_exports`, constructs the complete `CODE 0` table, and packages all
`CODE` resources.

See `SEGMENTS.md` for manifest syntax and restrictions.

## Resource inputs

Source-controlled resources can be compiled during the normal final link:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-source,Menus.r \
  -Wl,--mac68k-input-resource-source,Strings.r \
  hello.c -o Hello.bin
```

The option is repeatable and may be mixed with prebuilt resource forks:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-source,Menus.r \
  -Wl,--mac68k-input-resource-fork,Icons.rsrc \
  hello.c -o Hello.bin
```

For an explicit build intermediate or canonical round trip:

```sh
llvm-mac68k-rez compile Menus.r Strings.r -o Application.rsrc
llvm-mac68k-rez decompile Application.rsrc -o Application.canonical.r
```

The linker rejects duplicate keys and collisions with generated `CODE` or
`SIZE` resources. Source resources are final-link inputs and are incompatible
with `-r` and `--relocatable`. See `RESOURCES.md` for syntax and exact
round-trip behavior.

## AppleDouble

AppleDouble is a paired-file packer output:

```sh
llvm-mac68k-pack --format appledouble linked.elf -o Hello
# Produces Hello and ._Hello.
llvm-mac68k-verify Hello
```

## BinHex

BinHex 4.0 is available from both native Clang and the packer:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,binhex \
  hello.c -o Hello.hqx

llvm-mac68k-verify Hello.hqx
```

## Source-tree development

A build-tree Clang does not normally have the runtime installed beside its
resource directory. Point it at the source payload while iterating:

```sh
export MAC68K_RUNTIME_DIR="$PWD/llvm/utils/mac68k"
export PATH="$PWD/build/bin:$PATH"
build/bin/clang --target=m68k-apple-classic hello.c -o Hello.bin
```

## Compatibility installer

`install.sh` can install the source-side helpers against an existing Clang/LLD
build:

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
llvm-mac68k-rez
llvm-mac68k-verify
llvm-mac68k-segment
```

`mac68k-clang` remains a compatibility frontend for the single-resident-image
pipeline. Native `clang --target=m68k-apple-classic` is the installed turnkey
interface and is required for integrated segment manifests and resident symbol
resolution. Both paths compile or select the same binary32 and binary64
soft-float runtime objects.

## Host dependencies

The target-specific source and runtime are all installed from this tree. The
host-side linker, resource compiler, packer, verifier, and segment tools
currently require Python 3 in addition to Clang and LLD. Replacing those Python
programs with native C++ LLVM tools is a planned turnkey-completion step.

The installation contains only clean-room material. It does not install Apple
SDK headers, ROMs, System software, or Retro68 components.
