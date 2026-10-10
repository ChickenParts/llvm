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
The package receipt is `build/rom/RELEASE040/package/package-receipt.json` in the
feature evidence directory; independent checks are in
`package-independent-check.json`.

Packaging does not accept boot. The first next-cube/M68040 startup aborted
at PC 0x01000098: LLVM encoded `or.l #128,(0x0200d000,%a5)` with a truncated
16-bit displacement instead of the legal 68020 full-format 32-bit base
displacement. This is tracked by #117. The pinned original ROM and base disk
were unchanged; guest evidence is in
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-source-rom-20261010`.
#116 remains open until its guest-startup criterion is demonstrated.

Separate size experiments linked Os/Oz at 103968/100288 bytes of allocation,
using an additional original compat-sys5 memset C object. Those profiles and
that alternative runtime input have no guest acceptance and are not promoted
into the maintained O0/O1 build. The corrected capacity already accommodates O1.
Frozen historical 64 KB failures remain valid records of the gate then used.
