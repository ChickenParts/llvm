# RELEASE040 signed remainder codegen probe

**Probe date:** 2026-10-07

This read-only probe checks whether the `___modsi3` calls in RELEASE040's
optical-disk state machine indicate a M68040 code-generation opportunity. It
does not change the shared compiler, its configuration, original ROM inputs,
or the frozen ROM image.

The frozen O1 image is
`/mnt/build/llvm/nextstep-bringup/next82-firmware-o1-20261007/build/rom/RELEASE040/bin/mon`
(SHA-256 `9afbafad79a1e4ceb4cf0ee6e4082ba3699e058ccb3e566a698c872e9720896c`).
Its `dev_od.o` is 12,090 bytes of `__text`, SHA-256
`147b9b3f5129878baa6a5cf6d359e6e8d7408a416352c6deefa5852a52cc7afd`;
the original `dev/od.c` source hash is
`1918eed838340b40371ea7f2e250d474f4504395a3398f93a233e8c6b8204652`.
The object was built with the frozen profile compiler revision
`1d5e90a8ed2e`. The standalone probe below uses the existing shared compiler
at revision `9a56f351eb9d`, with the same M68040, NeXTSTEP target and O1
compile flags. No monitor relink was performed, so the probe does not claim a
new ROM size.

`od_fsm` occupies 3,242 bytes in the frozen object (`_od_fsm` at `0x5ea`, next
symbol `_odintr` at `0x1294`). Its relocation table has two `___modsi3` calls
at text offsets `0x72c` and `0x798`. The original state-machine source uses
signed `int` remainder for block/sector arithmetic (for example,
`dev/od.c:667,682-687`).

The isolated source contains a remainder-only function, quotient-only function,
and a function that consumes both results:

```c
int od_remainder(int block, int divisor) { return block % divisor; }
int od_quotient(int block, int divisor) { return block / divisor; }
void od_remainder_and_quotient(int block, int divisor, int *remainder,
                               int *quotient) {
  *remainder = block % divisor;
  *quotient = block / divisor;
}
```

The probe used the target and optimization flags from the maintained O1
`dev_od.o` rule. Include paths and RELEASE040 defines were omitted because the
standalone source has no includes or configuration-dependent code:

```sh
/mnt/build/llvm/metachicken-llvm/bin/clang --target=m68k-next-nextstep \
  --sysroot=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -mcpu=M68040 -std=gnu89 -O1 -ffreestanding -fcommon \
  -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic \
  -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float \
  -c modulo.c -o modulo.o
```

The object has 108 bytes of `__text`. Its function spans are 34 bytes for
`od_remainder`, 14 bytes for `od_quotient`, and 60 bytes for
`od_remainder_and_quotient`. The remainder-only function shuffles the two stack
arguments and calls `___modsi3`; quotient-only uses `divs.l`. When both values
are needed, current O1 codegen uses one `divs.l` for the quotient and computes
the remainder with `muls.l` followed by `sub.l`. This combined case does not
call the helper.

The target source explains the standalone result: `M68kISelLowering.cpp:139`
marks i32 `SREM`/`UREM` as `LibCall`, while i32 signed division is legal for
M68020 and later. `M68kInstrArithmetic.td:829-831` and
`MxDivLongSingleResult.s:3-7` document that long division returns quotient in
Dq and remainder in Dr; existing quotient-only codegen aliases Dr to Dq so it
does not clobber a live register.

There is a concrete MC/selection gap. Shared LLVM MC accepts
`divs.l %d3, %d0` on M68040 with bytes `4c 43 08 00`, but rejects
`divs.l %d3, %d0:%d1` at the colon as an unexpected operand token. GNU
`m68k-suse-linux-as` 2.45 accepts the pair syntax with `-m68040`; for example,
`divs.l 8(%sp), %d0:%d1` assembles to `4c6f 1c00 0008` and disassembles as
`divsl %sp@(8),%d0,%d1`. The same instruction is rejected with `-m68000` and
reported as requiring 68020 or later.

A 20-byte standalone candidate (GNU assembler ELF `.text` size) sign-extends
the 32-bit dividend into Dr with `move.l`, `swap`, and `ext.l`, performs the
pair divide, then returns Dr in D0:

```asm
_od_remainder_pair:
        move.l 4(%sp), %d0
        move.l %d0, %d1
        swap %d1
        ext.l %d1
        divs.l 8(%sp), %d0:%d1
        move.l %d1, %d0
        rts
```

GNU assembly accepted it for M68040. This is 14 bytes smaller than the
34-byte helper-calling remainder function in this small comparison. The frozen
ROM has 70 bytes between `___divsi3` and `___modsi3`, then 54 bytes between
`___modsi3` and `___umodsi3`; the corresponding compiler-rt archive members
have the same text sizes. These are baseline measurements only. No linked-image
savings are claimed because the helper may serve other call sites, the ROM was
not relinked, and other code already avoids the helper when quotient and
remainder are both needed.

The probe demonstrates a narrow M68040 remainder-lowering opportunity and a
missing LLVM MC register-pair form. It does not explain the 63,152-byte O1 ROM
budget overrun. Any implementation would need MC encoding/decoding and a
careful quotient/remainder selection rule before it could be evaluated on the
original ROM workload.

All scratch sources, objects, and disassembly are under
`/mnt/build/llvm/next82-od-modulo-probe-20261007`. The frozen monitor, O1
profile, shared build configuration, and archived NeXT inputs were left
unchanged; no new LLVM build, package, or guest run was done.

## Implemented acceptance

Issue #113 now uses the native 32-bit-dividend `DIVSL.L` form, which does not
require constructing a 64-bit dividend. The exploratory assembly above was
a syntax/size probe, not an accepted execution implementation. See
[NeXTSTEPM68kDivRemAcceptance.md](NeXTSTEPM68kDivRemAcceptance.md) for the
independently validated implementation, guest results and measured ROM change.
