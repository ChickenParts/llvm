# Unchanged-source RELEASE040 runtime check (2026-10-15)

Compiler code `8baeb1833268` passes the #180 build, image and packaging gates;
the shared compiler passes all 686 selected regressions. Fresh guest tests do
**not** establish candidate POST or disk-boot acceptance.

| ROM | RTC profile | Observed result |
| --- | --- | --- |
| Original stock v66 | MCS1850 | System test passed; original disk boots to a visible single-user shell. |
| Original stock v66 | MC68HC68T1 | System test passed; original disk boots to a visible single-user shell. |
| Source-built RELEASE040 | MCS1850 | Splash; startup SR restore fault before POST/monitor prompt. |
| Source-built RELEASE040 | MC68HC68T1 | Same splash/startup failure; no candidate disk-boot acceptance. |

All runs use the same existing QEMU binary, SHA-256
`ca60aba46273d8f905be522fc2d51ba55b53101477eb210b6a365eea9935faf5`,
with separate QCOW2 overlays over the unchanged original base disk (SHA-256
`1828eac6839743346d9874c7902f4d6c98993d4717ae29381dc9bc4db4349cf1`).
The historical binary checkpoint records source head
`cab637bf03bbf43eb458ba2116cba65473b9063b` and a preserved source patch hash;
this is not a claim that a current clean checkout produced a fresh binary.
The profile is next-cube/M68040, 64 MB, headless screenshot capture,
`-icount ns-per-insn=155,align=off,sleep=on`, `-rtc clock=vm`, SCSI unit 0.
Control boot command: `bsd mach_kernel -s`. No program deadline was imposed.
Each test-owned guest was operator-paused after observation. At final
verification, the MCS1850 stock-control host process had ended with status 143
(sender not established); the other four guests remained QMP-verified paused.
Captured POST/shell and candidate-fault evidence is preserved; a host exit
status is not used as a guest acceptance result.

## First fault and downstream console loop (#181)

A fresh candidate starts stopped at reset for hardware-breakpoint observation.
No ROM, guest data, register or source patch is applied. In
`drawOffScreenCompressedPicture`, generated code saves SR with a word store
into the high half of an int stack slot, then consumes the low half:

```text
0x01002bf2: move.w %sr,(20,%sp)
0x01002bfc: move.w (22,%sp),%d4
...
0x01002c36: move.w (14,%sp),%sr
0x01002c3a: movem.l (24,%sp),%d2-%d4/%a2-%a3
```

The breakpoint trace records SR `0x2710` and stack words `0x2710,0x8354`
after the save. Before the restore, D4's low word and the restore slot contain
`0x8354`. Restoring it clears supervisor mode, then the MOVEM faults. Exception
printing enters console initialization before full `mon_setup`; its
`mg_intrstat` field still contains the initial video-RAM-test pattern
`0x0000fe67`, while actual interrupt status is `0x20` (power bit `0x4` clear).
The observed `rtc_intr` loop is a downstream symptom, not proof of a faulty
RTC IRQ or a previously initialized field being overwritten.

Original `next/spl.h` declares `register int ret` with a `=dm` asm output but
writes only a word. Clang chooses an indirect i32 output when memory is
allowed; a `=d` control emits a direct register output. Thus the source relies
on the register alternative: its memory alternative does not fully define the
int output. This is classified as a GNU asm compatibility gap; a strict
compiler defect has not been established. Archived GCC 1.36 source allocates
eligible register-declared locals as pseudo-registers and expands asm outputs
through their RTL representation, but no historical compiler binary was run
and this alone does not prove its final M68k alternative selection.

[#181](https://github.com/ChickenParts/llvm/issues/181) tracks native
qualification. Do not repair original headers, inject attributes, initialize
guest fields, change ROM instructions, or reuse adapter-based runtime results.
An explicit, default-off register-output policy is proposed separately; no
compiler behavior has changed as part of this test report.

## Image formats and corrected handoff

The maintained packager emits three distinct formats:

| File | Format | File bytes |
| --- | --- | ---: |
| `mon.bin` | Raw padded ROM for QEMU `-bios` | 131072 |
| `mon.prom` | Motorola S-record text with 24-bit addresses | 251054 |
| `mon.srec` | Motorola S-record text with 32-bit addresses | 257578 |

The raw candidate hash is
`5ea921db860868b3320293f8b27a0325d84435e72ab47b11c328dbc64204c181`.
The previous frozen handoff remains intact; its `mon.prom` is text and must
not be passed directly to QEMU. The corrected, explicitly formatted candidate
bundle is `/mnt/build/llvm/next180-guest-acceptance-20261015/candidate-8baeb1833268/`.
It is build-qualified and runtime-blocked, not an accepted boot ROM.

Full results, hashes, launch manifests, screenshots and the fresh breakpoint
trace: `/mnt/build/llvm/next180-guest-acceptance-20261015/RESULT.json`.
The `sr-reproducer/` directory contains the minimal `=dm`/`=d` C, Ninja rules,
IR/assembly outputs and static source-oracle note. Existing compiler and
packaging evidence remains under `next180-static-retention-20261015`.
