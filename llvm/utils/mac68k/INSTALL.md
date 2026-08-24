# Installing the classic Mac 68K tools

Build Clang and LLD with the experimental M68k target, then install the
source-side runtime and launchers under a prefix:

```sh
sh llvm/utils/mac68k/install.sh "$HOME/.local"
```

The installer provides:

```text
mac68k-clang
mac68k-link
llvm-mac68k-pack
llvm-mac68k-verify
```

It also installs the runtime assembly, linker script, clean-room headers,
MacBinary serializer, AppleSingle serializer, resource-fork writer, and shared
verifier under `lib/llvm/mac68k`.

Place the prefix's `bin` directory in `PATH`. A staged LLVM build can be selected
without installing the compiler itself:

```sh
export MAC68K_CLANG="$PWD/build/bin/clang"
export MAC68K_LD_LLD="$PWD/build/bin/ld.lld"
export MAC68K_RUNTIME_DIR="$HOME/.local/lib/llvm/mac68k"
export PATH="$PWD/build/bin:$HOME/.local/bin:$PATH"
```

The native target is then available directly:

```sh
clang --target=m68k-apple-classic hello.c -o Hello.bin
clang --target=m68k-apple-classic \
  -Wl,--mac68k-format,applesingle \
  hello.c -o Hello.as
```

The compatibility wrapper exposes the same format selection without `-Wl`:

```sh
mac68k-clang hello.c -o Hello.bin
mac68k-clang --mac68k-format applesingle hello.c -o Hello.as
mac68k-clang --mac68k-format resource-fork hello.c -o Hello.rsrc
```

`mac68k-link` exposes the final-link pipeline to other build systems:

```sh
mac68k-clang -c hello.c -o hello.o
mac68k-link --mac68k-name Hello -o Hello.bin -- hello.o
```

Successful links are read back through `llvm-mac68k-verify`, which auto-detects
MacBinary III, AppleSingle v2, and raw resource forks.

The installer copies only clean-room material from this tree; it does not
install Apple SDK headers, ROMs, system software, or Retro68 components.
