# Opt-in native M68k FPU inline assembly

The M68k backend keeps its existing soft-float behavior by default. A CPU may
advertise a 68881/68882-compatible FPU without changing that behavior. Native
FPU register constraints are enabled explicitly with the target feature:

```sh
clang -target m68k-next-nextstep -mcpu=M68040 \
  -Xclang -target-feature -Xclang +native-fpu -S source.c
```

The feature requires a CPU with a 68881/68882-compatible FPU. It conflicts with
`-msoft-float`, and the driver does not enable it implicitly.

On Linux, explicitly selecting `-mhard-float` enables native FPU registers and
the hard-float calling convention: scalar floating arguments are stack-passed,
while scalar float and double results use FP0. This convention is incompatible
with the default soft-float result convention, which uses integer registers.
Libraries, including compiler-rt builtins and libm, must be built and selected
for the same convention as their callers. The standalone `+native-fpu` feature
continues to use the existing integer-return convention, including on NeXT.
On 68040 and later, Linux hard-float code uses native single- and double-
precision addition, subtraction, square root (when math errno is not required),
ordered and unordered comparisons and branches, 32-bit integer conversions,
and float/double width conversion. The float-to-integer lowering applies to
ordinary non-strict conversions; it does not implement strict exception
semantics. Multiplication and division retain runtime helper calls. Selecting
the ABI does not by itself supply matching runtime libraries.

An unconditional forced-precision multiply followed by a typed store is not
enough to implement IEEE multiplication: a subnormal result can be rounded
twice. For example, multiplying the double bit patterns `1ff29bfd8fd21a01`
and `2005128dab31988e` under round-to-nearest-even gives the correctly rounded
subnormal `000c412887e67381`; rounding first to 53 significant bits with an
extended exponent and then to double gives `000c412887e67382`.

On a physical 68040, denormalized operands to even implemented FPU operations
raise an unsupported-data-type exception. General IEEE arithmetic therefore
requires an operating system handler such as Motorola FPSP. QEMU execution
does not establish that this handler is installed on physical hardware.

With the feature enabled, Clang accepts the `f` inline-assembly constraint for
scalar `float` and `double` values. The backend allocates FPU registers and
uses typed single- and double-precision `FMOVE` instructions to transfer values
between those registers and memory. When only `+native-fpu` is selected,
binary arithmetic, comparisons, and conversions retain the soft-float helper
ABI. `+native-fpu` alone does not enable general native arithmetic; existing target
lowering can still use the FPU for supported unary operations such as absolute
value, negation, and square root. Double-to-float narrowing in this mode uses
a typed memory conversion; float-to-double widening retains its helper call.

An inline-assembly output constrained to `f` is materialized at its declared
`float` or `double` width through typed memory. This enforces both the IEEE
significand precision and exponent range before later code observes the value.
On M68040 and M68060, a register-to-register rounded move can narrow the
significand while retaining the extended exponent range, so it is not a
substitute for the typed memory boundary. When a frame store can reuse that
materialized byte representation, the backend copies its words at the original
store position; this avoids another FPU move changing the current exception
status.

If a function explicitly reads or writes FPSR/FPCR, the backend conservatively
orders its native-FPU inline assembly and control-register transfers, including
across basic blocks. This is a bounded ordering guarantee for the opt-in inline
assembly path, not a general C floating-point environment implementation.
Software helper operations retain their existing default round-to-nearest-even
behavior; the archived `floor.c` `rint` helper's prevailing-rounding comment does
not make that helper honor FPCR. The SDK's separate `FINT` inline path does obey
FPCR.

Original NeXT libm inline assembly can use the archived `fasinx`, `fscalel`,
`fremx`, and bare `fps`/`fpc` spellings. A discrete 68881/68882 supports the
extended operations directly. M68040 implements only `FABS` and `FSQRT` from
this set; M68060 also implements `FINT`. The other listed instructions enter
the selected CPU's unimplemented-FPU path and require an installed runtime
emulator. Select `+fpu-emulation` only when the target environment provides
that support:


The M68040 subset follows the M68040 User's Manual, Tables E-1 and E-2. The
M68060 gates follow its User's Manual, Tables 6-11 and 6-12: `FINT` is native
on the 68060, while the transcendental, `FREM`, and `FSCALE` operations listed
above still need emulation ([M68040 manual](https://www.nxp.com/docs/en/reference-manual/MC68040UM.pdf),
[M68060 manual](https://www.nxp.com/docs/en/data-sheet/MC68060UM.pdf)).

```sh
clang -target m68k-next-nextstep -mcpu=M68040 \
  -Xclang -target-feature -Xclang +native-fpu \
  -Xclang -target-feature -Xclang +fpu-emulation -S source.c
```

This feature records the runtime contract and permits those instructions in
assembly; it does not provide the emulator or verify a particular operating
system's FPSP exception path. QEMU's M68k CPU model emulates the instructions
directly.

The feature preserves the NeXTSTEP scalar ABI. Floating-point arguments remain
on the stack, `float` results use D0, and `double` results use D0:D1. FP0 and
FP1 are call-clobbered. FP2 through FP7 are callee-saved, and the compiler
saves their full extended-precision contents across calls.

For example, the feature allows typed FPU values in inline assembly while
leaving binary arithmetic lowering to the runtime:

```c
double add_in_asm(double left, double right) {
  double result = left;
  __asm__ volatile("fadd.x %1,%0" : "+f"(result) : "f"(right));
  return result;
}
```
