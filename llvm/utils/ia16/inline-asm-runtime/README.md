# IA16 inline-assembly segmented-memory runtime

This fixture compiles the same C inline-assembly output, input, and read/write
operands for all five memory models at `-O0` and `-O2`. The near-data models use
an explicitly far object; compact and large use the default far-data model.
Each cell runs with CS `0x1000`, the object segment `0x2000`, SS `0x3000`, and
DS `0x4000`. The assembly entry checks the actual far object and an untouched
DS-relative sentinel. A local C operand exercises the stack segment as well.
One assembly statement uses two offsets of the same far object, and a separate
input reads code-segment data through address space 7.
Direct LLVM IR memory inputs also check a DS-relative constant pool and an
SS-relative scalar spill, with different values at the same DS and SS offsets.
With A20 enabled, an AS2 stack pointer at `ffff:0030` is converted to an AS4
huge pointer; the guest checks that inline assembly writes wrapped physical
address `0x20` and leaves physical address `0x100020` untouched.
The test also builds and executes full and ThinLTO cells.

Run against a matching compiler and linker build:

```
OUT_DIR=/mnt/build/llvm/inline-asm-runtime \
CLANG=/path/to/clang LD_LLD=/path/to/ld.lld OBJCOPY=/path/to/llvm-objcopy \
ruby llvm/utils/ia16/inline-asm-runtime/run.rb
```

`MODELS`, `OPTIMIZATIONS`, and `LTO_MODES` can select space-separated subsets;
the defaults are all five models, `O0 O2`, and `none full thin`. `QEMU` selects
the emulator. The runner saves commands, binary/source hashes, disassembly,
disk images, guest traces, and process IDs. It runs each guest with
`-display none` and waits for and reaps it. The QEMU 486 model exercises the
real-mode result; the separate instruction audit rejects non-8086 instructions
in linked code, and NASM assembles the boot sector with `cpu 8086`.
