# IA-16 small-model MZ runtime fixture

This fixture validates a linker-produced DOS MZ image with separate near code
and DGROUP segments. It checks a nonzero entry offset, an explicit DGROUP stack,
and the memory allocation in the MZ header, then starts the EXE through DOS
`EXEC` under FreeDOS 1.4 with about 24 KB left available. The startup code sets
DS from the linker-provided `__DGROUP__` segment alias because DOS enters an EXE
with DS and ES pointing at the PSP, clears BSS, and verifies that CS, DS, and SS
have the expected relationship before calling C.

The C payload reads initialized near data, verifies zero-initialized BSS, writes
BSS, and calls through a near function pointer stored in DGROUP. A second image
points that function pointer at a valid function with the wrong result; the DOS
parent must report that child as a failure. Hand-built MZ control programs run
first to validate the FreeDOS disk, memory-limiting parent, and QEMU exit signal,
including the parent's child-failure path, before a linker-produced MZ file is
used.

The optional `--far-call-probe` mode adds a focused segmented-call regression while leaving
the default payload and linker layout unchanged. It conditionally compiles `mz_far_service`
as a far function in `.farservice`; that function calls `mz_near_helper` through a volatile
near pointer in the same section. `runtime-far.ld` puts `.farservice` at VMA `0x20` and LMA
`0x820`, so the loader relocation must supply selector `0x80` while the existing DGROUP
selector remains `0x100`. Before the good payload is run, the host gate checks the input
relocations and IA-16 disassembly for CALL FAR, RETF, and the indirect near call, checks the
link map's VMA/LMA, and reads the actual selector words at the MZ DOS-loader relocation sites.
The probe mode skips the built-in default-layout lane because this test uses the alternate
explicit linker script.

Run that focused mode with:

```sh
ruby llvm/utils/ia16/mz-runtime/run.rb \
  /mnt/build/llvm/metachicken-llvm \
  /mnt/build/llvm/issue63-validation/mz-runtime-far \
  --freedos /path/to/freedos.img \
  --far-call-probe
```

This is a small MZ relocation and calling-convention regression, not qualification of a full
application or a separate 8088/86Box consumer.

Run the full fixture with the candidate toolchain. It checks both the explicit
script layout and the linker’s built-in default MZ layout:

```sh
ruby llvm/utils/ia16/mz-runtime/run.rb \
  /mnt/build/llvm/metachicken-llvm \
  /mnt/build/llvm/issue63-validation/mz-runtime \
  --freedos /path/to/freedos.img
```

To confirm the legacy minalloc failure without entering its known-bad entry
header, run the old EXE in the same constrained DOS environment:

```sh
ruby llvm/utils/ia16/mz-runtime/run.rb \
  /mnt/build/llvm/metachicken-llvm \
  /mnt/build/llvm/issue63-validation/mz-runtime-red \
  --freedos /path/to/freedos.img \
  --legacy-exe /mnt/build/llvm/issue63-validation/m4-old.exe
```

The runner uses NASM, mtools, and QEMU from `PATH` (or the `NASM`, `MCOPY`, and
`QEMU` environment variables). It does not impose a wall-clock timeout; the
guest signals success or failure through QEMU's ISA debug-exit device.
