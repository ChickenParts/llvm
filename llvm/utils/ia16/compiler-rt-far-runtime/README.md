# IA-16 far compiler-rt runtime test

This fixture tests the opt-in far ABI for compiler-generated runtime calls in
small-model code. The C payload uses variable 32-bit and 64-bit left,
logical-right, and arithmetic-right shifts, multiplication, signed division
and remainder, and unsigned division and remainder. The near CORE and SERVICE
functions each make compiler-generated calls to `__ashlsi3`, `__lshrsi3`, and
`__ashrsi3`. A separate `ia16_far` function, `mz_service_shift`, returns a
variable 32-bit logical right shift and is called through its far ABI by the
SERVICE entry. The runner requires the far function's own section to contain
the far relocation triplet for `__lshrsi3`. The 32-bit shift counts are 0, 1,
15, 16, and 31; the 64-bit counts are 0, 1, 31, 32, and 63. The startup code
calls a near CORE function; CORE calls the far SERVICE entry, which calls a
near SERVICE function in the same segment.

The linker script gives CORE, SERVICE, DGROUP, and the compiler-rt runtime the
same VMA with separate physical origins. It collects `.fartext.*` from the
medium archive into an executable runtime segment. The image checks the MZ
entry, DS/ES/SS, stack position, callee-saved register canaries, local stack
canaries, and arithmetic results for shift counts 0, 1, 31, 32, and 63.

The runner also compiles the same C source without `-mia16-far-runtime` and
links it against the default small archive. That control must fail with LLD's
`R_386_PC16` cross-origin diagnostic before creating an EXE. The enabled image
is executed by FreeDOS through the memory-capped EXEC parent from the adjacent
`mz-runtime` fixture. The runner repeats the enabled link and guest run with
FullLTO and ThinLTO bitcode, checking that the mode flag still selects far
compiler-rt calls and the `.fartext.*` output segment.

The compact-model lane uses the large runtime archive and checks that
`.fardata.*` and `.farbss.*` are collected into DGROUP before running the same
arithmetic through FreeDOS.

Run with the compiler and LLD built from the feature branch, the corresponding
small, medium, and large compiler-rt archives, and a FreeDOS floppy image:

```sh
ruby llvm/utils/ia16/compiler-rt-far-runtime/run.rb \
  /path/to/toolchain \
  /mnt/build/llvm/issue370-far-runtime/runtime-acceptance \
  --freedos /path/to/freedos.img \
  --medium-archive /path/to/lib/baremetal/medium/libclang_rt.builtins-ia16.a \
  --large-archive /path/to/lib/baremetal/large/libclang_rt.builtins-ia16.a \
  --small-archive /path/to/lib/baremetal/libclang_rt.builtins-ia16.a
```

The runner uses NASM, mtools, and QEMU from `PATH` (or the `NASM`, `MCOPY`,
and `QEMU` environment variables). QEMU runs headless with an explicit 486 CPU
and exits through an ISA debug-exit device; the runner imposes no wall-clock
timeout.
