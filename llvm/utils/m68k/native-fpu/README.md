# Linux M68k hard-float smoke test

This fixture independently checks stack arguments and FP0 scalar returns in
both directions between C and assembly. It checks ordinary single- and
double-precision add/subtract, upward rounding for one single-precision tie,
and the accrued inexact flag. A second executable checks native f32/f64 square
root, including NaN results; it is built with `-fno-math-errno`. The executables
require a Linux-compatible M68k runtime with an FPU and a working dynamic loader. They do
not qualify physical-68040 FPSP,
subnormals, the full C floating-point environment, or other operations.

Build with Ruby and Ninja, supplying an explicitly matched compiler, sysroot,
startup object, libc directory, linker, and output directory:

```
ruby llvm/utils/m68k/native-fpu/build.rb CLANG SYSROOT CRT1 LIBCDIR LLD OUTDIR
```

Append a path to the hard-float compiler-rt archive to build `muldiv`,
`muldiv-vectors`, `muldiv-precision`, and `muldiv-shared`. The vector tests use
a Ruby exact-rational oracle; the precision test passes raw binary64 operands
through assembly and checks all four rounding modes under extended, single, and
double FPCR precision. `muldiv-shared` runs the same matrix through a shared
library; install `lib292mul.so` in the guest library path. These tests do not
qualify enabled-trap delivery or a physical 68040 FPSP. Append the
matching mlibc `options/ansi/include` directory as an eighth argument to build
the `mlibc` fixture, which checks shared-library floating calls, formatting,
parsing, and the `fenv_t` layout and rounding controls.

For the separate soft-float mlibc and compiler-rt pair, run:

```
ruby llvm/utils/m68k/native-fpu/build-soft.rb CLANG SYSROOT CRT1 LIBCDIR LLD OUTDIR SOFT_BUILTINS MLIBC_ANSI_HEADERS
```

Run the resulting `mlibc-soft` and `muldiv-soft` executables in a suitable
guest. When the source tree supplies it, `mlibc-fenv-soft` also checks the
soft-only fenv behavior. Soft arithmetic currently supports nearest rounding;
the tests do not claim hardware-style exception reporting for it.

The `convert` executable checks signed and unsigned i32 conversions and
float/double width conversion, including directed rounding, a subnormal input,
and overflow. The `compare` executable checks ordered and unordered
comparisons and direct branches. Run `OUTDIR/abi-addsub`, `OUTDIR/sqrt`,
`OUTDIR/convert`, `OUTDIR/compare`, and `OUTDIR/strict` in a suitable guest;
exit status zero is success. The strict fixture uses constrained LLVM IR to
check that unused operations still raise and accrue exception flags. It does
not qualify enabled traps. The fixture
calls into libc startup only with integer/pointer ABI
values, so it
cannot establish a complete hard-float libc or compiler-rt build.

The `strict-fma-bits` and `strict-fma64-bits` fixtures use the exact Rational
oracle for binary32 and binary64, respectively, across all five static
rounding modes, signed zeros, subnormals, normals, infinities, quiet and
signaling NaNs, overflow, cancellation, and deterministic random triples.
Each fixture also selects every dynamic FPCR rounding mode for tie and
fused-versus-unfused controls. They check returned bits, current and accrued
FPSR status, and unchanged FPCR. The `strict-fma64-host` Ninja target runs both
kernel matrices with host UBSan. To build the f64 guest fixture from
`build.rb`, select the targets explicitly:

```
M68K_NATIVE_FPU_TARGETS='strict-fma-bits strict-fma64-bits' ruby llvm/utils/m68k/native-fpu/build.rb CLANG SYSROOT CRT1 LIBCDIR LLD OUTDIR HARD_BUILTINS
```

These checks do not qualify enabled-trap delivery or physical 68040 FPSP.

To verify the Linux hard-float compiler-rt unwind data, run:

```
ruby llvm/utils/m68k/native-fpu/verify-runtime-cfi.rb \
  --llvm-mc /path/to/llvm-mc \
  --llvm-nm /path/to/llvm-nm \
  --llvm-objdump /path/to/llvm-objdump \
  --clang /path/to/clang \
  --readelf /path/to/readelf
```

The check assembles the comparison, integer-conversion, width-conversion,
exception-raiser and multiply/divide helpers. It decodes each function's FDE
and checks the CFA and return-address row at every reachable instruction using
the disassembled stack changes. It also compiles the seven hard-float C helper
sources with `-O3` and asynchronous unwind tables, then checks their function
records. GNU `readelf` performs the frame decoding because the current
`llvm-dwarfdump` cannot resolve `R_68K_PC32` relocations in these relocatable
M68k objects.

The `strict-call-args` fixture checks ordinary C call boundaries with direct,
indirect and variadic callees. Assembly observers read the incoming argument
bits and FPSR before any FP data transfer. The cases cover selected/unselected
signaling NaNs, prior accrued flags, integer-conversion inexact status,
bitcast/select round trips, all four FPCR rounding modes and an FP0 result
returned after the observer call. Repeat this executable at O0 and with full
and thin LTO in addition to the normal O2 build. These are disabled-trap
checks; they do not establish physical hardware or enabled-trap behavior.

### Hatari supervisor-mode enabled exception control

This independent synthetic ROM tests CPU exception vectors, without a guest OS.
It first checks the accrued FPSR flags with OPERR and INEX masked, then checks
that enabled direct `fsqrt(-1)` and extended `1/3` reach vectors 52 and 49.
It repeats the enabled checks through compiler-generated constrained f32 square
root and division, linked to a supplied M68k hard-float compiler-rt archive.
Direct and constrained f32 controls additionally check divide-by-zero (50),
overflow (53), underflow (51) and signaling NaN (54). These cases also enable
INEX, or OPERR for signaling NaN. Handlers must arrive in the expected order;
continuation without the corresponding exception fails. The ROM abandons the exception frames and does not test trap
restart, precise frame contents or an FPSP handler.

With Ruby, Ninja, Hatari with UAE softfloat support, Clang, LLD, llvm-objcopy
and a matching builtins archive available, use absolute paths:

```sh
ruby llvm/utils/m68k/native-fpu/build-hatari-trap.rb \
  "$CLANG" "$LLD" "$OBJCOPY" "$HARD_BUILTINS" "$OUTDIR"
ruby llvm/utils/m68k/native-fpu/run-hatari-trap.rb \
  "$HATARI" "$OUTDIR/trap.rom" "$OUTDIR"
mkdir -p "$OUTDIR/68060"
ruby llvm/utils/m68k/native-fpu/run-hatari-trap.rb \
  "$HATARI" "$OUTDIR/trap.rom" "$OUTDIR/68060" 68060
```

The build script invokes Ninja. The runner defaults to 68040 and also accepts
68060. It uses SDL dummy drivers and a fresh private working directory under
OUTDIR with HOME unset, disables disk devices, refuses a host-wide Hatari
configuration, and verifies the CPU, exact vector sequence, and ROM exit
status in `hatari-trap.log`. Record the compiler, Hatari, ROM, and archive
hashes for any reported result. Linux SIGFPE, physical CPUs, and OS FPSP
require separate qualification.

`M68K_NATIVE_FPU_TARGETS=strict-fpclass-guest` builds an optional guest that
checks all 1024 FP classification masks for binary32 and binary64. It uses a
strict operation followed by a raw select, covers both signs of signaling and
quiet NaNs and boundary values, and verifies FPSR after classification. Run
it on the intended hard-float M68k guest; emulated status checks do not
qualify enabled traps or physical hardware.
