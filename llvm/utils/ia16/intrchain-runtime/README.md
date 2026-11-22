# IA16 interrupt-chain FLAGS stack-layout diagnostic

`flags-stack-probe.c` is an LLVM-owned COM probe for MS-DOS 6.22. It calls the
real INT 2Fh AX=1200h handler through `ia16_intrchain`, with the same `0x0243`
input FLAGS used by ChickenDOS's original differential probe. Eight calls use
the same C function and register inputs while a volatile VLA changes the
stack position below the call site, local addresses, and stack contents. The
COM1 transcript records a C caller SP sample immediately before the noinline
chain helper and the returned FLAGS mask (`0x08D5`). This is not the DOS
handler-entry SP; the helper adds the same fixed stack offset below the sample
for all eight calls.

The register frame is `(AX,BX,CX,DX,SI,DI,BP,DS,ES,FLAGS) =
(1200,B1B1,C1C1,D1D1,5151,D7D7,B9B9,PSP,E5E5,0243)`. The target address is
read from the live INT 2Fh vector in the IVT. The probe uses
`--target=ia16-pc-none-omf -march=8086 -mmemory-model=small -std=gnu23 -Oz`
with freestanding/no-builtin/no-stack-protector/no-split-stack options.

The runner builds out of tree with Ninja and can launch the program through
ChickenDOS's existing `msdos_guest.rb` runner. It does not impose a guest
timeout. It checks that the guest ran all eight displacements and that the
sampled SP changed. It reports returned FLAGS values without asserting a
historical DOS value: AX=1200h arithmetic FLAGS are an observation of DOS's
handler path and can vary with its execution context.

Example, with paths supplied by the caller:

```sh
ruby llvm/utils/ia16/intrchain-runtime/run.rb \
  --clang "$IA16_CLANG" \
  --ld "$IA16_LD" \
  --builtins "$IA16_BUILTINS" \
  --out "$EVIDENCE/stack-probe" \
  --boot-image "$MSDOS622_IMAGE" \
  --msdos-runner "$CHICKENDOS/test/dos_tests/msdos_guest.rb" \
  --guest-out "$EVIDENCE/stack-probe-guest"
```

Use a new `--guest-out` for each run. Compare runs built with the same source,
linker, runtime archive, and boot image when investigating stack-layout effects.

## Recorded result

With Clang revision `30f1696858760213a9f61152065880d42163c7d0`, the pinned
MS-DOS 6.22 boot image SHA-256 `439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0`,
and `flags-stack-probe.c` SHA-256
`e958a69ef1af57e3e61fdfe4acf0b1afb28c4d989f98c185ae02197c07c37e2a`, the
transcript was:

```text
ICFLAGS_BEGIN
PAD 0002 SP FFCE FLAGS 0084
PAD 0004 SP FFCC FLAGS 0080
PAD 0008 SP FFC8 FLAGS 0084
PAD 0010 SP FFC0 FLAGS 0090
PAD 0020 SP FFB0 FLAGS 0090
PAD 0040 SP FF90 FLAGS 0094
PAD 0080 SP FF50 FLAGS 0090
PAD 0100 SP FED0 FLAGS 0094
ICFLAGS_DONE
```

The same AX=1200h request produced both `0x0080` and `0x0094` in this one
compiler build across VLA cases with different SP samples and stack layouts.
In these samples CF stays clear; AF and PF vary. This establishes a correlation
between the DOS result and the tested call context; it does not prove that SP
alone caused the change or identify which DOS instruction changes those bits.
It also does not indicate a missing input FLAGS push or returned FLAGS copy in
Clang's lowering. The existing synthetic-handler runtime separately checks
those transfer rules, including the IRET frame and caller IF.

## Compiler-free control

`flags-layout-control.asm` is a raw NASM COM control for the same DOS service.
It reads the live INT 2Fh vector, sets the same GPR and segment inputs, builds
an IRET frame with `0x0243`, sets live handler-entry FLAGS to `0x0043` (IF/TF
clear), and far-jumps to the vector. It repeats the calls at fixed handler-entry
SP values. The first instruction at the IRET return address is `PUSHF`, so the
printed mask is captured before the control code changes FLAGS. No Clang
lowering or IA16 interrupt-chain helper is used.

Build and run it with the Ruby/Ninja runner:

```sh
ruby llvm/utils/ia16/intrchain-runtime/run-raw.rb \
  --nasm "$NASM" \
  --out "$EVIDENCE/raw-control" \
  --boot-image "$MSDOS622_IMAGE" \
  --msdos-runner "$CHICKENDOS/test/dos_tests/msdos_guest.rb" \
  --guest-out "$EVIDENCE/raw-control-guest"
```

With the same pinned MS-DOS image, `flags-layout-control.asm` SHA-256
`f1f79e51bf1d05b99ada042399316a6893f1b793f1382a8c846ca2c5879da64b`, and
the resulting COM SHA-256
`534d00eaa44759bdbe8342c40d6fa87c954476dcbb37df7d3807d01d605fc24b`, the
transcript was:

```text
ICRAW_BEGIN
SP FFD2 FLAGS 0080
SP FFD4 FLAGS 0090
SP FFD6 FLAGS 0094
SP FFDA FLAGS 0080
SP FFCE FLAGS 0084
SP FFCC FLAGS 0080
SP FFC8 FLAGS 0080
SP FFC0 FLAGS 0080
SP FFB0 FLAGS 0084
SP FF90 FLAGS 0080
SP FF50 FLAGS 0080
SP FED0 FLAGS 0084
ICRAW_DONE
```

AF and PF both vary in this raw path while CF stays clear. The masks `0x0080`
and `0x0094` from the original comparison both occur in this single raw COM
run, at actual handler-entry SP values `0xFFD2` and `0xFFD6`. Together with the
C probe, this demonstrates that DOS can return different arithmetic FLAGS
masks across tested execution contexts without Clang involved in the raw
calls. The experiments establish context-correlated DOS output, not that SP
alone is causal, which DOS instruction determines the bits, or that the
original consumer's exact handler-entry SP matches these controls. The C probe
sampled SP before its helper; this NASM control reports the actual
handler-entry SP. Neither diagnostic asserts a historical AF/PF value.

The deterministic transfer suite is documented in
[`../interrupt-runtime/README-intrchain.md`](../interrupt-runtime/README-intrchain.md).
Its Ruby/Ninja runner covers three pointer forms at O0/O2/Oz, including an
AF-clear input with an AF-set return. This tests the compiler contract separately
from the observed DOS values. The consumer expectation is tracked in
[ChickenDOS #178](https://github.com/ChickenParts/ChickenDOS/issues/178).
