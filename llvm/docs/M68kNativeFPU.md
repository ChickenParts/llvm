# Opt-in native M68k FPU inline assembly

The M68k backend keeps its existing soft-float behavior by default. A CPU may
advertise a 68881/68882-compatible FPU without changing that behavior. Native
FPU register constraints are enabled explicitly with the target feature:

```sh
clang -target m68k-next-nextstep -mcpu=M68040 \
  -Xclang -target-feature -Xclang +native-fpu -S source.c
```

The feature requires a CPU with an 68881 or 68882 FPU. It conflicts with
`-msoft-float`, and the driver does not enable it implicitly.

With the feature enabled, Clang accepts the `f` inline-assembly constraint for
scalar `float` and `double` values. The backend allocates FPU registers and
uses typed single- and double-precision `FMOVE` instructions to transfer values
between those registers and memory. Floating-point arithmetic in ordinary C or
LLVM IR still uses the existing soft-float runtime helpers; native arithmetic
selection and libm instruction support are not part of this slice.

The feature preserves the NeXTSTEP scalar ABI. Floating-point arguments remain
on the stack, `float` results use D0, and `double` results use D0:D1. FP0 and
FP1 are call-clobbered. FP2 through FP7 are callee-saved, and the compiler
saves their full extended-precision contents across calls.

For example, the feature allows typed FPU values in inline assembly while
leaving arithmetic lowering to the runtime:

```c
double add_in_asm(double left, double right) {
  double result = left;
  __asm__ volatile("fadd.x %1,%0" : "+f"(result) : "f"(right));
  return result;
}
```
