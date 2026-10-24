# IA-16 Pentium and MMX support

The IA-16 target is also the 16-bit execution mode of the retro X86 toolchain.
Its supported development envelope therefore extends beyond the 8086–80486
release baseline to the original Pentium and Pentium MMX.

## CPU spellings

Clang, LLVM CodeGen, and MC accept `i586`, `pentium`, `80586`,
`pentium-mmx`, and `pentium_mmx`. CPU selection uses the option of each tool:

```text
clang -march=pentium-mmx
llc -mcpu=pentium-mmx
llvm-mc -mcpu=pentium-mmx
```

For Clang, scalar Pentium is selected with `-march=80586` or
`-march=pentium`. The matrix passes the declared CPU through `-march` for
compilation and assembly emission, and through `-mcpu` for the independent
`llvm-mc` CPU-floor audit. These option spellings are not interchangeable.
This interface correction does not by itself certify the supplemental MMX
features or resolve outstanding MMX ABI tests.

## Scalar system intrinsics

`<x86intrin.h>` selects the IA-16-native `ia16intrin.h` implementation. It
bridges instructions with architectural 32-bit registers through memory
operands so the ordinary IA-16 allocator never has to materialize a general
`GR32` value.

The IA-16 C data model makes `unsigned int` 16 bits and `unsigned long` 32 bits.
Accordingly, the header exposes `__ia16_u32` as an `unsigned long` architectural
lane and uses it for CPUID inputs and outputs, MSR indices, and CR4 values. A
CPUID output array must contain four `__ia16_u32` lanes; using an
`unsigned int[4]` is diagnosed rather than silently truncating all four results.

The canonical interfaces are:

- `__ia16_cpuid` and `__ia16_cpuid_count`, with one output pointer per
  EAX/EBX/ECX/EDX lane;
- `__ia16_rdtsc`, `__ia16_rdmsr`, and `__ia16_wrmsr`;
- `__ia16_read_cr4` and `__ia16_write_cr4`;
- `__ia16_cmpxchg8b`, which returns success and updates the caller's expected
  qword with the observed memory value.

For source compatibility, the header also provides `__cpuid`, `__cpuidex`,
`__rdtsc`, `_rdtsc`, `__readmsr`, `__writemsr`, `__readcr4`, and `__writecr4`,
plus the original `__ia16_readmsr`, `__ia16_writemsr`, `__ia16_readcr4`, and
`__ia16_writecr4` wrapper names. These aliases retain the same explicit 32-bit
type contract; they do not restore the erroneous 16-bit `unsigned int` ABI.

The wrappers carry the minimum compiler CPU attributes required by their
instruction class. A lower-floor translation unit can use them from a function
with a matching local `target("arch=...")` attribute. CPU detection, privilege
level, and operating-system permission remain the caller's responsibility:
CPUID is not universal on every early 486-class implementation, and MSR/CR4
access is privileged.

The generic `__builtin_ia32_readeflags_u32` and
`__builtin_ia32_writeeflags_u32` are 32-bit-target builtins. IA-16 diagnoses
their use, including with `-march=i386`: selecting a later CPU does not change
the 16-bit C `unsigned int` signature to match their 32-bit LLVM intrinsics.
`__has_builtin` alone is not evidence that an operation is valid for this data
model or available on the running CPU. The qualified IA-16 FLAGS and automatic
CPU/CPUID discovery interface is tracked separately in
[issue #242](https://github.com/ChickenParts/llvm/issues/242).

## Current MMX contract

MMX register allocation and instructions are available through the X86 MMX
intrinsics and inline assembly. The initial IA-16 coverage deliberately uses
memory-to-MMX, packed arithmetic, MMX-to-memory, and `EMMS`; it does not depend
on unavailable 32-bit general registers for `MOVD` transfers.

Both `<mmintrin.h>` and `<x86intrin.h>` select the same IA-16-native MMX
implementation. The ordinary i386/x86-64 `mmintrin.h` remains unchanged behind
the target dispatcher; it is not parsed on IA-16 and therefore cannot route
classic MMX names through SSE2 instructions or impose eight-byte `__m64`
alignment.

## Public intrinsic header

The IA-16 MMX surface provides the classic constructors, conversions, packed
arithmetic, saturating arithmetic, pack/unpack, multiply, bitwise, compare,
shift, and `EMMS` interfaces without including SSE/SSE2 headers or assuming
32-bit general registers. Both Intel `_mm_*` and historical `_m_*` spellings are
available.

The IA-16 `__m64` type and its internal lane aliases use two-byte ABI alignment,
matching the target data layout. The implementation deliberately uses MMX memory
operands and `%mm0` rather than `MOVD` through a 32-bit general register, so it
remains compatible with the backend's split-`i32` design.

The headers remain available when the translation unit's default CPU is scalar
Pentium or even an earlier IA-16 floor. A function-local `target("mmx")`
attribute can therefore enable MMX intrinsics and the `y`/`Ym` inline-assembly
constraints without requiring global `-mmmx`. Actual MMX instructions still
pass through the final Pentium-MMX opcode-floor check.

## `__m64` function ABI

Clang represents public `__m64` values as `<1 x i64>` in LLVM IR. LLVM always
scalarizes a one-element vector before calling-convention assignment. IA-16 then
applies its established illegal-`i64` split rather than inventing a second MMX
calling convention:

- by-value arguments occupy four consecutive little-endian 16-bit stack slots,
  with two-byte alignment;
- by-value results use AX, DX, CX, and BX from least- to most-significant word;
- MM0–MM7 are never C ABI argument or return registers;
- no hidden `sret` or `byval` pointer is inserted merely because the source type
  is `__m64`.

This keeps scalar Pentium code, Pentium-MMX code, hand-written assembly, and
foreign 16-bit objects on the same function ABI. MMX registers remain an
implementation detail inside a function; callers still issue `EMMS` at the
normal architectural boundary after MMX use.

## Atomic boundary

The frontend's lock-free contract follows the available instruction set.
Processors before 80486 do not claim always-lock-free byte or word C atomics,
because the complete operation set requires `XADD` and `CMPXCHG`. From 80486
through Pentium MMX, aligned 8- and 16-bit atomics are advertised as lock-free.
Ordinary 32- and 64-bit atomics remain library-backed because IA-16 keeps
ordinary `i32` and `i64` split across 16-bit registers. The backend now follows
this same width contract: unsupported operations expand to `__atomic_*`
libcalls (or loops around compare-exchange libcalls), with 16-bit C `int`
memory-order arguments. Programs using these calls need a platform atomic
runtime; the compiler builtins archive does not supply a generic libatomic.
Segmented atomic accesses remain diagnosed as unsupported.

`__ia16_cmpxchg8b` is an explicit Pentium operation, not a declaration that
ordinary 64-bit C atomics are lock-free. It bridges the architectural
EAX:EDX/EBX:ECX register pairs through the existing split-`i64` ABI while the
generic atomic-width contract remains capped at 16 bits.

## Dogfood matrix

Run the expanded matrix with:

```sh
python3 ia16-tests/run-retro-matrix.py build/bin
```

Its default Cartesian product contains 2,520 cells:

- seven CPU floors: 8086, 80186, 80286, 80386, 80486, 80586, Pentium MMX;
- five memory models;
- six optimization levels;
- three debug modes;
- ELF and OMF;
- hardware and soft-float modes.

The Pentium-MMX hardware-floating-point cells define
`IA16_MATRIX_USE_MMX=1` and forcibly include
`ia16-tests/matrix-mmx-dogfood.h`. That additional corpus uses the standard
`<mmintrin.h>` interface, emits a real packed add, and passes and returns
`__m64` through a noinline C function boundary. Soft-float cells retain the
Pentium-MMX CPU floor but do not force MMX use, matching the backend policy that
disables the MMX register class under `-msoft-float`. Every emitted assembly
file is reparsed by `llvm-mc` at the exact CPU floor.

The matching combined runner is:

```sh
python3 llvm/utils/ia16/run-retro-release-acceptance.py \
  --source-dir "$PWD" \
  --build-dir "$PWD/build-ia16-retro" \
  --report-dir "$PWD/../ia16-retro-results/candidate" \
  --expected-branch BRANCH \
  --expected-head FULL_SHA
```

This extended runner supplements the existing 1,800-cell 8086–80486 release
contract. It is intended for development and dogfooding of the strengthened
retro X86 toolchain.
