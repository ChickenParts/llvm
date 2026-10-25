# IA-16 carry regression runtime

This fixture runs the minimized issue #237 input-structure reproducer as a raw
8086 boot image. The probe and its observation callbacks are separate C
translation units so the compiler must preserve the original external-call and
register-allocation shape. QEMU writes the four observed CX values to debugcon
and exits through `isa-debug-exit` after the result record is emitted.

Run with a compiler toolchain and an output directory under `/mnt/build/llvm/`:

```sh
ruby llvm/utils/ia16/issue237-carry-runtime/run.rb \
  /mnt/build/llvm/metachicken-llvm \
  /mnt/build/llvm/issue237-carry-runtime-current
```

The default run builds and executes `-O0`, `-O2`, `-Os`, and `-Oz` using Ninja.
It expects the first observation from each iteration to be
`444F,444F,444E,444F`; the interleaved structure-equality observations must all
be true. The runner stores QEMU output, commands, image hashes, and the compiler
version in the output directory's `results.json`.
