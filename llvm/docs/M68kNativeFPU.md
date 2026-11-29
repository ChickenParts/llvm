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

On Linux, explicitly selecting `-mhard-float` with `-mcpu=68040` or
`-mcpu=68060` enables native FPU registers and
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
ordinary non-strict conversions. The strict implementation supports raw-bit
graphs for selected operations and rejects unsupported constrained operations
and graphs. A private integrated compiler and source-built runtime were tested
with the M68k CodeGen and MC suites, Linux hard- and soft-float guests, and
full and thin LTO status controls. These tests cover disabled-trap behavior
for the constrained graphs described in
`M68kStrictFPUPlan.md`. The standalone Hatari 68040 control also verifies
enabled OPERR and INEX vectors for strict square root and division. Frontend
`FENV_ACCESS` remains disabled. OS signal delivery, handler-visible exception
details, and physical hardware remain unqualified. Selecting the ABI does not
by itself install matching runtime libraries.

Supported raw graphs can pass f32/f64 arguments to ordinary direct, indirect
and variadic C calls without routing those arguments through FPU registers.
This preserves signaling-NaN bits and the preceding operation's FPSR during
argument setup. All floating arguments of such a call must have supported raw
producers. Call-produced FP inputs, musttail, operand-bundle and other calling
convention cases are not included in this raw-call qualification.


An unconditional forced-precision multiply followed by a typed store is not
enough to implement IEEE multiplication: a subnormal result can be rounded
twice. For example, multiplying the double bit patterns `1ff29bfd8fd21a01`
and `2005128dab31988e` under round-to-nearest-even gives the correctly rounded
subnormal `000c412887e67381`; rounding first to 53 significant bits with an
extended exponent and then to double gives `000c412887e67382`.

Build compiler-rt separately for the hard ABI with
`COMPILER_RT_M68K_HARD_FLOAT_BUILTINS=ON` and a Linux M68k target. This option
compiles the builtins for `-mcpu=M68040 -mhard-float` and installs the archive in a
`hard-float` subdirectory of the normal runtime library directory. The Clang
Linux driver selects this directory for `-mhard-float` and does not silently
fall back to the soft-float compiler-rt archive if it is missing. The default
runtime for this ABI is compiler-rt; an explicitly selected alternative must
use the same FP0 result convention. Build and select mlibc and other libraries
for the same ABI as well.

Linux soft-float compiler-rt uses distinct M68000, M68010 and M68020-and-later
archives. Clang selects the tier from the target CPU when compiler-rt is
requested. An M68000 archive can use user-mode reads of SR to preserve CCR;
those reads are privileged on M68010 and later. Missing tier archives are not
silently replaced with another tier. The availability of compiler-rt builtins
alone does not supply the old-CPU atomic runtime needed by every consumer.

The multiplication and division helpers temporarily change FPCR and FPSR for
their extended-precision round-to-odd intermediate. For finite nonzero
operands they save both registers, mask exceptions for the intermediate,
capture its inexact status, and restore both registers before the final typed
conversion. They preserve that conversion's FPSR across the return-value
reload. Their special-value path keeps the original control mode and preserves
the operation's FPSR across the typed store and reload. The acceptance fixture
checks rounding modes, special values and accrued flags in QEMU. Hatari takes
the enabled inexact vector for a strict single-precision division. Physical
68040 behavior and delivery to OS signal handlers require separate tests.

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

The ChickenOS mlibc soft-float environment is a separate configuration from
the hard-FPU environment. Its software arithmetic uses nearest rounding and
does not automatically report hardware exception flags; its `fesetround`
rejects other modes. A soft build does not require FPU instructions or the
68040 unsupported-data handler.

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
