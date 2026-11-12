# Linux M68k hard-float smoke test

This fixture independently checks stack arguments and FP0 scalar returns in
both directions between C and assembly. It checks ordinary single- and
double-precision add/subtract, upward rounding for one single-precision tie,
and the accrued inexact flag. It requires a Linux-compatible M68k runtime with
an FPU and a working dynamic loader. It does not qualify physical-68040 FPSP,
subnormals, the full C floating-point environment, or other operations.

Build with Ruby and Ninja, supplying an explicitly matched compiler, sysroot,
startup object, libc directory, linker, and output directory:

```
ruby llvm/utils/m68k/native-fpu/build.rb CLANG SYSROOT CRT1 LIBCDIR LLD OUTDIR
```

Run `OUTDIR/abi-addsub` in a suitable guest; exit status zero is success. The
fixture calls into libc startup only with integer/pointer ABI values, so it
cannot establish a complete hard-float libc or compiler-rt build.
