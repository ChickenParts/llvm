# IA-16 byte packing execution regression

Run the exhaustive 8086 execution check with a built IA-16 toolchain, Ruby,
Ninja, NASM, GNU `ld` with `elf_i386` support, and QEMU:

```sh
QEMU_I386=/path/to/qemu-system-i386 ruby llvm/utils/ia16/byte-pack-runtime/run.rb \
  /path/to/llvm-build /mnt/build/llvm/byte-pack-validation
```

The fixture checks all 65,536 byte pairs at `-O0`, `-O2`, `-Os`, and `-Oz`.
It exercises byte arguments with nonzero stack-slot padding and dirty caller
registers, nonvolatile byte-memory packing, volatile byte-memory fallback,
live register values with additional stores, constant high/low bytes, and a
word-input negative control that must preserve low-word high bits. QEMU exit 33
means success; 65 means a failed check. The runner does not impose a program
deadline.

Each optimization lane keeps its Ninja file, objects, assembly, image, and QEMU
log in the output directory.
