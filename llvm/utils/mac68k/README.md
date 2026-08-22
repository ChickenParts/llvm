# Classic 68K Macintosh bootstrap

This directory is the first self-contained classic Mac OS path for LLVM's M68k
backend.  It keeps LLVM's normal ELF32 object model as the build-time
intermediate and serializes the linked image into the format the classic
Segment Manager actually loads: `CODE` resources in a resource fork.  The
portable output is a MacBinary III file containing an `APPL` resource fork.

This is deliberately **not** a Mach-O target.  Classic 68K Mac OS did not load
Mach-O executables, and representing `CODE` resources as ELF until the final
serialization step keeps `llvm-readobj`, `llvm-objdump`, LTO, and LLD useful.

## Bootstrap contract

The first slice is intentionally narrow and mechanically checked:

* one movable near-model `CODE 1` segment, with a maximum resource size of
  32 KiB including its four-byte segment header;
* one `CODE 0` jump-table entry that loads segment 1 and enters `_start`;
* PC-relative code only; absolute, GOT, TLS, and other unsafe relocations are
  rejected by the packer;
* no writable globals, BSS, constructors, exceptions, or separate segments;
* `main(void)` is called using LLVM's existing M68k C ABI, then `_ExitToShell`
  terminates the process;
* only clean-room scalar types and no-argument traps are provided.  A complete
  Pascal Toolbox calling convention and Universal Interfaces compatibility are
  separate compiler work, not papered over by incorrect prototypes.

These restrictions make the generated application genuinely movable instead of
silently baking an ELF link address into a relocatable Macintosh code resource.

## Build a minimal application

Assuming an LLVM build with the M68k target and the M68k LLD backend enabled:

```sh
build/bin/llvm-mc \
  -triple=m68k-unknown-elf \
  -filetype=obj \
  llvm/utils/mac68k/crt0.s \
  -o crt0.o

build/bin/clang \
  --target=m68k-unknown-elf \
  -mcpu=M68000 \
  -mcmodel=small \
  -ffreestanding \
  -fno-pic \
  -fvisibility=hidden \
  -fno-asynchronous-unwind-tables \
  -fno-unwind-tables \
  -fno-exceptions \
  -nostdinc \
  -Illvm/utils/mac68k/include \
  -c llvm/utils/mac68k/examples/minimal.c \
  -o minimal.o

build/bin/ld.lld \
  --emit-relocs \
  --gc-sections \
  -T llvm/utils/mac68k/mac68k.ld \
  crt0.o minimal.o \
  -o minimal.elf

llvm/utils/mac68k/llvm-mac68k-pack \
  minimal.elf \
  -o Minimal.bin \
  --resource-fork Minimal.rsrc \
  --name Minimal
```

`Minimal.bin` is suitable for transfer through a modern filesystem or archive
without losing the resource fork.  Decode the MacBinary file on a classic Mac,
or import it into an emulator disk with a tool that understands MacBinary.  The
optional `Minimal.rsrc` is useful for inspection and for disk-image tooling that
accepts a resource fork directly.

The output is reproducible when `SOURCE_DATE_EPOCH` is set.  The packer uses no
third-party Python modules.

## Why `-fno-pic`?

For the current M68k backend, the small static code model emits direct
PC-relative references for local code and data.  Generic ELF PIC, by contrast,
uses a GOT that the bootstrap A5 world does not yet provide.  Hidden visibility
prevents unnecessary PLT/GOT indirection across translation units.  The final
`--emit-relocs` link retains enough relocation metadata for the packer to reject
anything that would stop `CODE 1` from moving safely.

## Next compiler-facing milestones

1. Add a dedicated `m68k-apple-macos-elf` Clang driver toolchain and install
   this runtime as a sysroot.
2. Add an explicit classic Pascal calling convention with 16-bit stack slots,
   reverse parameter order, callee cleanup, and documented result placement.
3. Add A5-relative writable globals and multi-segment jump-table generation.
4. Grow clean-room Toolbox headers around tested trap wrappers rather than
   importing Retro68's GCC/binutils patches or GPL implementation.
5. Add an emulator smoke test that launches the generated MacBinary application
   under a System 6/7 machine.
