# Installing the classic Mac 68K bootstrap tools

After building Clang and LLD with the M68k target, install the source-side
runtime and launchers under a prefix:

```sh
sh llvm/utils/mac68k/install.sh "$HOME/.local"
```

Place the prefix's `bin` directory ahead of other compilers in `PATH`. The
installed `mac68k-clang` launcher locates the runtime, invokes the LLVM Clang and
LLD found in `PATH`, and packages successful links as classic MacBinary
applications.

A staged LLVM build can be selected explicitly without installing the compiler
itself:

```sh
export MAC68K_CLANG="$PWD/build/bin/clang"
export PATH="$PWD/build/bin:$HOME/.local/bin:$PATH"
mac68k-clang hello.c -o Hello.bin
```

The installer copies only clean-room bootstrap material from this tree. It does
not install Apple SDK headers, ROM files, system software, or any Retro68
component.
