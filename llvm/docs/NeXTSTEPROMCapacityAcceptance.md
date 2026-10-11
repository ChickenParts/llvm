# RELEASE040 ROM capacity and packaging

The 1988 Release 0.8 README describes a 27C512 and a 65,536-byte
allocation limit. The selected RELEASE040 configuration instead defines
MEGABIT. Its original `sys/locore.s` sets SCR2_ROM_1M and selects CRC
coverage through monitor+0x20000. The archived srec2crc program also
supports a 1 Mbit ROM. Thus RELEASE040 has 131,072 bytes of capacity.

The maintained CMake manifest, allocation gate and Ruby packager now use
the selected release configuration. Absent MEGABIT or MEGABIT=0 selects
65,536 bytes; an active definition selects 131,072. Malformed or conflicting
values fail. The allocation gate includes loadable segment virtual sizes,
including BSS, and excludes nonloaded LINKEDIT metadata. The package records
the release path, hash, options and selected capacity. Original sources remain
unchanged.

Validation on 2026-10-10 used the shared compiler at fb56cc0c5613 and a
separate feature build under `/mnt/build/llvm/next82-rom-capacity-20261010`.
`ninja helper-tests rom-package` passed 95 Ruby tests and 501 assertions,
plus the optimization-profile checks. New tests cover both capacity boundaries,
BSS, LINKEDIT exclusion, malformed configuration and independent bitwise CRCs.
An independent checker verified actual package CRCs and all S-record counts,
checksums, addresses and payload bytes.

The O1 monitor raw link is byte-identical to the frozen #113 candidate:

| Measurement | Bytes |
| --- | ---: |
| Raw Mach-O | 143812 |
| Loadable allocation | 128368 |
| TEXT | 99424 |
| DATA, including BSS | 28944 |
| Capacity remaining | 2704 |
| Initialized package payload | 128336 |
| Packaged PROM | 131072 |

Raw SHA-256: `2cc44ab4c256911e3f5d442a266e9ae330967c27d461aa116b5d9dcadbc86f3b`.
PROM SHA-256: `79c33c24bea258324757391a6e5c205f7f7e58253a332112cb5d4cb2a298470d`.
The historical independent checks are in `package-independent-check.json`.
The mutable build directory has since been rebuilt; use the frozen #113 raw
candidate and dated reports when inspecting this earlier compiler revision.

Packaging does not accept boot. The first next-cube/M68040 startup aborted
at PC 0x01000098: LLVM encoded `or.l #128,(0x0200d000,%a5)` with a truncated
16-bit displacement instead of the legal 68020 full-format 32-bit base
displacement. This is tracked by #117. The pinned original ROM and base disk
were unchanged; guest evidence is in
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-source-rom-20261010`.
Subsequent guest-startup evidence is recorded below; full self-test and kernel
boot remain separate acceptance gates under #82.

Separate size experiments linked Os/Oz at 103968/100288 bytes of allocation,
using an additional original compat-sys5 memset C object. Those profiles and
that alternative runtime input have no guest acceptance and are not promoted
into the maintained O0/O1 build. The corrected capacity already accommodates O1.
Frozen historical 64 KB failures remain valid records of the gate then used.

## Startup after the full-displacement compiler fix

The complete maintained O1 recipe rebuilt with shared compiler 03e00cea55a9.
The resulting raw Mach-O occupies 143908 bytes; loadable allocation is 128464,
initialized payload is 128432, and remaining ROM capacity is 2608 bytes.
PROM SHA-256 is
`d50819d7f625b02c7fdea8af259c51095d74a0cad41d0cbaed855d5758f6ae52`.
Frozen artifacts, their original package receipt, and an independent bitwise
CRC/S-record checker are under
`/mnt/build/llvm/issue117-root-acceptance-20261010/rom`.

The pinned QEMU guest clears the earlier startup failure, initializes its
console, displays NeXT ROM Monitor 2.0 (v57 Warp9/X15 beta), and responds to
its help command. Evidence is in
`/mnt/build/llvm/nextstep-bringup/guest-runs/next117-source-rom-20261010`,
including `interactive.png`. Original source, SDK, ROM and disk are unchanged;
the guest uses a disposable disk overlay. This satisfies the capacity issue's
packaging and pinned-startup checks, not complete firmware boot acceptance.

The older frozen image reports exception #2 while polling the SCC DMA CSR.
The guarded volatile CSR adapter from #119 resolves that fault in a fresh O1
image. Hardware-reference and original ROM accesses are 32-bit; making the
pointee volatile preserves the required access width without changing QEMU.
The new image passes that SCC path and responds to monitor help. It reaches
RTC tick POST failure 0x91 (#125), and explicit disk boot reaches a SCSI
message 2 reset loop (#126). Full POST and kernel boot remain unaccepted.
Fresh provenance and evidence are documented in
[the original-source build plan](NeXTSTEPOriginalBuildPlan.md#dma-csr-guest-checkpoint-2026-10-11);
they do not replace this earlier frozen image's receipt.

Shared compiler 75bf6f6ddfb0 additionally fixes signed compact-displacement
round trips. Its incremental Ninja build and 549 selected backend/MC/driver
regression tests pass. That later disassembler fix does not change this
frozen ROM's compiler provenance.
