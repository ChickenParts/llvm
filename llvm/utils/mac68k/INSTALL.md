# Installing the classic Mac 68K tools

Build Clang and LLD with the M68k target, then install the source-side runtime
and launchers under a prefix:

```sh
sh llvm/utils/mac68k/install.sh "$HOME/.local"
```

The installer provides:

```text
mac68k-clang
llvm-mac68k-pack
llvm-mac68k-verify
```

Place the prefix's `bin` directory in `PATH`. A staged LLVM build can be selected
without installing the compiler itself:

```sh
export MAC68K_CLANG="$PWD/build/bin/clang"
export PATH="$PWD/build/bin:$HOME/.local/bin:$PATH"
mac68k-clang hello.c -o Hello.bin
```

The installed driver locates its runtime automatically, invokes Clang and LLD,
packages successful links, and reads the generated application back through the
verifier. The installer copies only clean-room material from this tree; it does
not install Apple SDK headers, ROMs, system software, or Retro68 components.
