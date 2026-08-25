# IA-16 Pentium and MMX support

The IA-16 target is also the 16-bit execution mode of the retro X86 toolchain.
Its supported development envelope therefore extends from the 8086 through the
original Pentium and Pentium MMX.

## CPU spellings

Clang, CodeGen, and MC accept the historically useful and canonical spellings:

- `80386` and `i386`;
- `80486` and `i486`;
- `80586`, `i586`, and `pentium`;
- `pentium-mmx` and `pentium_mmx`.

`pentium-mmx` enables the original MMX feature set directly. It does not require
an auxiliary `-mmmx` flag, although `-mmmx` and `-mno-mmx` remain available for
explicit feature control. The frontend defines the normal `__i586__`,
`__pentium__`, `__pentium_mmx__`, and `__MMX__` macros for that CPU.

Pre-386 selections no longer inherit the generic X86 `i386` identification
macros. This is important for DOS and firmware headers that choose incompatible
32-bit declarations when `__i386__` is present.

## Scalar Pentium contract

The scalar Pentium floor includes the modeled instructions and registers added
after the 80486, including RDTSC, RDMSR, WRMSR, CMPXCHG8B, and CR4 forms. The
final MC encoder enforces the selected floor after instruction selection and
pseudo expansion, so compiler-generated code cannot bypass the same boundary
used for direct assembly.

IA-16 keeps ordinary `i32` illegal even on Pentium. Thirty-two- and sixty-four-
bit C values continue to use split 16-bit lowering unless a specific historical
instruction has an explicitly modeled IA-16 use.

## Native MMX contract

The original Pentium MMX opcode set is available to register allocation,
intrinsics, and inline assembly. The final encoder uses a deliberately closed
unprefixed-0F allowlist and rejects later MMX extensions and SSE-family forms,
even when a later feature is forced manually.

The initial implementation favors memory-to-MMX, packed arithmetic,
MMX-to-memory, and `EMMS`. It deliberately avoids requiring 32-bit general
registers for `MOVD`, preserving the backend's split-`i32` invariant.

## Public intrinsic header

`<x86intrin.h>` has a dedicated IA-16 path when `__MMX__` is enabled. It
provides classic constructors, conversions, packed and saturating arithmetic,
pack/unpack, multiply, bitwise, compare, shift, and `EMMS` interfaces without
including SSE/SSE2 headers or assuming 32-bit general registers. Both Intel
`_mm_*` and historical `_m_*` spellings are available.

The IA-16 `__m64` type uses two-byte ABI alignment, matching the target data
layout. The implementation uses MMX memory operands and `%mm0` rather than
`MOVD` through a 32-bit general register.

The stock standalone `<mmintrin.h>` remains shared with modern X86 and still
routes many classic names through SSE2. Consolidating the IA-16 implementation
behind both public include paths is remaining header cleanup; the native MMX
API itself is already usable through `<x86intrin.h>`.

## Atomics by CPU floor

Clang advertises always-lock-free byte and word atomics only from the 80486
floor, where CMPXCHG and XADD complete the generic operation set. Earlier CPUs
can still lower the narrower LLVM IR `atomicrmw xchg` case through XCHG, but
that does not justify a type-wide C/C++ lock-free guarantee. IA-16 never claims
32-bit sync compare-and-swap because ordinary `i32` remains split.

## Dogfood matrix

Run the expanded matrix with:

```sh
python3 ia16-tests/run-retro-matrix.py build/bin
```

Its default Cartesian product contains 2,520 cells:

- seven CPU floors: 8086, 80186, 80286, 80386, 80486, Pentium, Pentium MMX;
- five memory models;
- six optimization levels;
- three debug modes;
- ELF and OMF;
- hardware and soft-float modes.

The Pentium-MMX hardware-floating-point cells compile with the native
`-mcpu=pentium-mmx` spelling and enable the freestanding corpus's real
`MOVQ`/`PADDW`/`MOVQ`/`EMMS` sequence. Soft-float cells retain the CPU floor but
do not force the MMX corpus. Every emitted assembly file is reparsed by
`llvm-mc` at the exact declared CPU floor.

The matching combined runner is:

```sh
python3 llvm/utils/ia16/run-retro-release-acceptance.py \
  --source-dir "$PWD" \
  --build-dir "$PWD/build-ia16-retro" \
  --report-dir "$PWD/../ia16-retro-results/candidate" \
  --expected-branch BRANCH \
  --expected-head FULL_SHA
```

The extended runner is the preferred development and dogfood matrix. The
original 1,800-cell 8086-through-80486 runner remains available for comparison
with earlier evidence archives.
