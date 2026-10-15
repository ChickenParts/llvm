# Original NeXT ROM pointer-volatility acceptance (2026-10-15)

Compiler implementation `cea88abe2584` is integrated in `metachicken` and
available from `/mnt/build/llvm/metachicken-llvm`. The default-off
`-fgnu-volatile-pointer-accesses` mode supplies the explicit legacy pointer
access contract approved in `NeXTSTEPVolatilePointerDesign.md`. It preserves
source types and ABI, and leaves ordinary compiler defaults unchanged.

## Compiler and unchanged-source build

Independent specification and quality reviews found no blocking issues.
Private validation passes 694 tests, with 17 AArch64 tests unavailable; shared
validation passes all 711 selected tests. The suites include optimized repeated
reads/writes, access width, direct arrays/VLAs, nested subobjects, bitfields,
complex/vector values, discarded values, aggregate copies and sret, atomics,
Objective-C ivars/runtime exclusions and unsupported GC aggregate diagnostics.

Original firmware builds with the previous native qualification flags plus
`-fgnu-volatile-pointer-accesses`, at O1/no-inline. All 60 compiler-input
identities and 52 maintained helper tests / 243 assertions pass. Original boot
and diagnostics link as MH_PRELOAD with their 57344-byte payloads. RELEASE040
allocates 106064 of the original 131072-byte capacity, with 106032 payload
bytes. Reset entry, original host-tool identities and package CRC checks pass.

The SCC poll now uses a longword read rather than the former byte read:

```text
0x01003862: move.l (4,%a3),%a0
0x01003866: move.l (%a0),%d0
0x01003868: and.l #0x01000000,%d0
```

Source reset writes also remain present. This qualifies the source/MMIO
contract in #119 without treating ordinary nonvolatile load narrowing as a
compiler defect. No original C/header/assembly, ROM instructions, QEMU device
width or guest state was patched. The previously approved generated Git version
suffix remains the only source-edit exception.

## Fresh guest results

All guests use separate disposable overlays over the original disk and the
same pinned QEMU binary/profile as the preceding tests. No program deadline
was imposed. The shared raw image is byte-identical to the final private image.

| ROM | RTC profile | POST | Original disk boot |
| --- | --- | --- | --- |
| Stock v66 | MCS1850 | Passed | Visible single-user shell |
| Stock v66 | MC68HC68T1 | Passed | Visible single-user shell |
| Source-built RELEASE040 | MCS1850 | RTC error 91 (#125) | Interactive root shell; marker command succeeds |
| Source-built RELEASE040 | MC68HC68T1 | Passed | Interactive root shell; marker command succeeds |

Both fresh shared candidates boot with `bsd mach_kernel -s`, execute
`echo LLVM119-ROM-BOOT`, print the marker and return to the root prompt.
The native source-built ROM now passes SCC and boots the original disk. Its
full POST acceptance applies to MC68HC68T1; the newer RTC register contract
remains in reopened #125. The old #125 closure depended on the removed header
adapter and does not establish unchanged-source MCS1850 POST acceptance.

This executes the source-built ROM against the original disk's bootloader,
kernel and userspace. It does not establish runtime acceptance of the newly
compiled standalone boot image, a rebuilt kernel/OS, WindowServer, desktop,
networking or every device. Those remain separate #82/#97/#98 gates. The
previous SCSI reset loop in #126 does not reproduce in these fresh boots.

QEMU SHA-256:
`ca60aba46273d8f905be522fc2d51ba55b53101477eb210b6a365eea9935faf5`.
Original base disk SHA-256:
`1828eac6839743346d9874c7902f4d6c98993d4717ae29381dc9bc4db4349cf1`.
The existing QEMU binary has historical checkpoint provenance; this is not a
claim of a fresh clean QEMU source build. The profile is next-cube/M68040,
64 MB, `-icount ns-per-insn=155,align=off,sleep=on`, `-rtc clock=vm`, SCSI unit 0.
At receipt capture all six test-owned guests are QMP-verified paused.

## Receipts and handoff

Evidence directory: `/mnt/build/llvm/next119-volatile-pointers-20261015/`.
`shared-receipt.json` records compiler/runtime archive/image identities and the
separate packaging gates. `RESULT.json` records guest observations, hashes,
launches and final paused states. `shared-rom-disassembly.txt` preserves the
actual SCC instruction sequence. Source/helper and regression logs accompany
those files; the original base-disk, stock-firmware and QEMU hashes were
rechecked after guest execution.

New frozen bundle: `qualified-cea88abe2584/` in the evidence directory. It
contains boot, diagnostics, raw ROM, both S-record forms and the separate
receipts. All older handoffs remain intact. For QEMU `-bios`, use raw
131072-byte **mon.bin**, SHA-256:
`b3edfa5182386b34c119bdcda3872d30671ce2d931074d23672270a2af5a193b`.
`mon.prom` and `mon.srec` are Motorola S-record text, not raw ROM files.
