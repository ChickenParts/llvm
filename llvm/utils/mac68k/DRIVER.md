# Classic Macintosh driver tools

## `mac68k-clang`

`mac68k-clang` is the integrated source driver for the current classic
Macintosh 68000 ABI slice. It compiles and statically links ordinary
ELF32/M68k inputs, packages the resulting movable runtime image as a MacBinary
`APPL`, and verifies the container before reporting success.

```sh
mac68k-clang hello.c -o Hello.bin
```

Compile-only modes remain ordinary Clang operations:

```sh
mac68k-clang -c hello.c -o hello.o
mac68k-clang -S hello.c -o hello.s
```

The driver supplies these ABI defaults:

- `m68k-apple-classic-elf`, `M68000`, and the small code model;
- freestanding, static, non-PIC code with builtins disabled;
- function/data sections and LLD garbage collection;
- A4 reserved for the runtime image base and A5 reserved for the Macintosh
  application world;
- hidden visibility and no implicit unwind or exception metadata;
- clean-room headers, `crt0.s`, compiler/memory helpers, `mac68k.ld`, LLD, the
  resource serializer, and the structural verifier.

Namespaced output controls:

```text
--mac68k-name NAME
--mac68k-creator FOURCC
--mac68k-resource-fork PATH
--mac68k-emit-elf PATH
--mac68k-preferred-size BYTES
--mac68k-minimum-size BYTES
--mac68k-size-flags INTEGER
--mac68k-no-verify
--mac68k-print-commands
--mac68k-help
```

## `mac68k-link`

`mac68k-link` is the linker-compatible half of the same pipeline. It accepts
ELF32/M68k object files and GNU-style linker arguments, compiles the bundled
runtime, invokes `ld.lld`, packages the retained relocation image, and verifies
the resulting application. This is the interface used by the in-tree native
Clang toolchain work rather than teaching Clang's generic ELF linker about
resource forks.

```sh
mac68k-clang -c hello.c -o hello.o
mac68k-link --mac68k-name Hello -o Hello.bin -- hello.o
```

Relocatable links are passed directly through to LLD:

```sh
mac68k-link -r one.o two.o -o combined.o
```

The linker frontend accepts the common output controls under their
`--mac68k-*` names. Its tool and runtime overrides are:

```text
--mac68k-clang PATH
--mac68k-ld-lld PATH
--mac68k-runtime-dir PATH
MAC68K_CLANG
MAC68K_LD_LLD
MAC68K_RUNTIME_DIR
```

`--mac68k-no-verify` is intended only for packager debugging. Normal links fail
if the emitted MacBinary/resource/runtime structure cannot be read back.

`ld.lld` must be discoverable beside the selected Clang or through `PATH`.
The wrapper compiles each source with Clang, then invokes LLD directly with
`-m m68kelf`; it does not depend on the host GCC linker driver. Object and archive
inputs retain their order, including `-L`, `-l`, `-Wl,` and `-Xlinker` arguments.
Response files are diagnosed as unsupported.
