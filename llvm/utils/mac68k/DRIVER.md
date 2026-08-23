# `mac68k-clang`

`mac68k-clang` is the integrated driver for the first classic Macintosh 68000
ABI slice. It keeps normal LLVM ELF32/M68k objects and an ELF executable as the
inspectable intermediate format, then serializes a successful link into a
classic MacBinary `APPL` file.

A minimal build is one command:

```sh
llvm/utils/mac68k/mac68k-clang hello.c -o Hello.bin
```

Compile-only modes remain ordinary Clang operations:

```sh
llvm/utils/mac68k/mac68k-clang -c hello.c -o hello.o
llvm/utils/mac68k/mac68k-clang -S hello.c -o hello.s
```

The driver supplies the bootstrap ABI defaults automatically:

- `m68k-unknown-elf`, `M68000`, and the small code model;
- freestanding, static, non-PIC code;
- A4 reserved for runtime expansion and A5 reserved for the Macintosh global
  world;
- hidden symbol visibility and no implicit unwind or exception metadata;
- the clean-room bootstrap headers;
- `crt0.s`, `mac68k.ld`, LLD, and the classic resource serializer.

Additional output controls are deliberately namespaced:

```text
--mac68k-name NAME
--mac68k-creator FOURCC
--mac68k-resource-fork PATH
--mac68k-emit-elf PATH
--mac68k-preferred-size BYTES
--mac68k-minimum-size BYTES
--mac68k-size-flags INTEGER
--mac68k-print-commands
```

The following environment variables override tool discovery for staged builds
and CI:

```text
MAC68K_CLANG
MAC68K_RUNTIME_DIR
```

This driver currently targets the mechanically checked, single-segment
bootstrap ABI. It will grow in place as writable globals, runtime relocation,
constructors, Toolbox bindings, and additional segments are enabled; callers do
not need to replace their front-end command when those capabilities arrive.
