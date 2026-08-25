# IA-16 Pentium and MMX support

The IA-16 target is also the 16-bit execution mode of the retro X86 toolchain.
Its supported development envelope therefore extends beyond the 8086–80486
release baseline to the original Pentium and Pentium MMX.

## CPU spellings

The backend and MC layer accept `i586`, `pentium`, `80586`, `pentium-mmx`, and
`pentium_mmx`. Until Clang's IA-16 frontend accepts the two MMX CPU spellings
directly, invoke the compiler as:

```text
-mcpu=80586 -mmmx
```

The expanded matrix runner translates only its `pentium-mmx` compiler cell to
that pair. It leaves the CPU spelling intact for `llvm-mc`, so the assembly
audit still proves the declared MMX floor.

## Current MMX contract

MMX register allocation and instructions are available through the X86 MMX
intrinsics and inline assembly. The initial IA-16 coverage deliberately uses
memory-to-MMX, packed arithmetic, MMX-to-memory, and `EMMS`; it does not depend
on unavailable 32-bit general registers for `MOVD` transfers.

The stock `mmintrin.h` is not yet the IA-16 public API. It currently rejects the
IA-16 architecture, and many of its classic MMX entry points are implemented
with SSE2 target attributes for modern 32- and 64-bit X86. IA-16 code should use
LLVM MMX intrinsics or carefully bounded inline assembly until the header is
split into a genuine MMX implementation that does not assume SSE2.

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

The Pentium-MMX hardware-floating-point cells enable `-mmmx` and the
freestanding matrix corpus emits a real `MOVQ`/`PADDW`/`MOVQ`/`EMMS` sequence.
Soft-float cells retain the Pentium-MMX CPU floor but do not force MMX use,
matching the backend policy that disables the MMX register class under
`-msoft-float`. Every emitted assembly file is still reparsed by `llvm-mc` at
the exact CPU floor.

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
contract. It is intended for development and dogfooding while Pentium/MMX
frontend and header integration are completed.
