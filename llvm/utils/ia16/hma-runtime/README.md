# IA-16 HMA split-segment guest

`run.rb` builds a bootable QEMU floppy for each selected IA-16 memory model and
optimization level. The boot sector enables A20, copies the linked code into
`ffff:0010`, installs a far interrupt vector, and invokes it with foreign DS,
ES and SS. The handler selects a low data/private-stack segment, takes a nested
interrupt, checks CS-relative reads and writes and AS7-to-far conversion, then
checks an identity-preserving LLVM cast from an aliasing FFFE far pointer to
FFFF-relative data, and returns either normally or through a tail vector. A saved-register far callback
then enters on the same owned stack. The boot sector checks both far selectors,
low data results, and restored DS, SS and SP. A debug-port byte and
`isa-debug-exit` report the result.

The guest also checks IF/DF on the tail and callback paths, mixed AS0/2/3/7
memory transfers, zero-length operations, overlap, and an unsigned 0x8001-byte
copy. Its FFFE/FFFF alias check exercises a representable LLVM `addrspacecast`.
Before entering the HMA, a low-code-segment probe casts a huge pointer with a
different selector to CS-relative data and reads through the resulting alias.

Run with a validated candidate compiler and linker, for example:

```
OUT_DIR=/mnt/build/llvm/hma-acceptance \
CLANG=/path/to/clang LD_LLD=/path/to/ld.lld OBJCOPY=/path/to/llvm-objcopy \
ruby llvm/utils/ia16/hma-runtime/run.rb
```

`MODELS` defaults to `tiny small medium compact large` and `OPTIMIZATIONS` to
`O0 O2 Oz`. QEMU is headless and has no program deadline. Each invocation owns
and waits for its guest. A20 must remain enabled for the HMA checks to describe
physical addresses correctly. This fixture does not by itself prove arbitrary
NMI timing or all stack-wrap cases.
