# Source-kernel SCSI DMA tail trace (#214)

The 2026-10-20 source-built fsck milestone remains valid on the retained
kernel. The source-kernel failure now has a reduced, traced reproduction.
No LLVM, original OS source, or QEMU production code changed during this
investigation.

## Exact replay identity

The running binary was
`/home/blanham/projects/NeXT/sidequests/llvm-ethernet-20261005/public-work/final/qemu-system-m68k`,
SHA-256 `ca60aba46273d8f905be522fc2d51ba55b53101477eb210b6a365eea9935faf5`.
Its preserved checkpoint records source `cab637bf03bbf43eb458ba2116cba65473b9063b`
plus `preserved-source.patch`, SHA-256
`356d89ff840b59578d2001f4dc30ffb8443c3d1ee39a4999924d431a798db571`.
That patch already contains the earlier promoted-short-tail repair; simply
applying that repair again cannot address this reproduction.

The current manifest is
`/mnt/build/llvm/nextstep-bringup/guest-runs/kernel-multiuser-candidate-20261020/launch.json`.
The source kernel image remains SHA-256
`81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`.
The historical `nextstep-scsi-tail-qemu/build` binary is a different binary
and was not used in this replay.

Supported trace events were queried on this exact executable and enabled
through QMP before running the existing `./raw-read-tail8` probe. Traces went
to the manifest's `-D` log. The guest was stopped and events disabled after
capture. The trace snapshot is
`/mnt/build/llvm/next-batch-20261020/multiuser/investigation/tail8-pinned-trace-20261021.log`,
SHA-256 `0e515189ae501b8d9cd6675b02eca244ca7b122ef5b433c17ff0095879dfe893`.

## First failing request

The probe opens `/dev/rsd0a` read-only, seeks to logical block 168, and reads
2048 bytes into virtual buffer `0x4028`. The physical request is READ(10),
LBA 656, four sectors. Prior paired tests show that the same read into
`0x4020` succeeds on this kernel and that both buffer shapes succeed on the
retained kernel.

Trace lines 3-11 show the command parsed, the backend supplying all 2048
bytes, and ESP receiving the data. Lines 16-29 show the driver programming
the descriptor:

| Field | Value |
| --- | --- |
| Initial address | `0x051b4028` |
| Main descriptor limit | `0x051b4820` |
| Main descriptor length | 2040 bytes |
| Continuation | Original driver's DMA tail buffer |
| CSR | `0x07000000`: ENABLE, SUPDATE, READ |

The decisive trace is:

```text
next_scsi_dma_transfer stage=entry ... requested=2048 aligned=0 base=0x51b4028 csr=0x7000000 next=0x51b4028 ... limit=0x51b4820
next_scsi_dma_transfer stage=complete ... requested=2048 aligned=2032 base=0x51b4028 csr=0x7000000 next=0x51b4818 ... limit=0x51b4820
```

Here `stage=complete` is a trace label for returning from the transfer
function; the CSR's COMPLETE bit (`0x08000000`) is **not** set. The model has
committed 2032 bytes, leaving eight bytes before the main descriptor's
limit. The next observed DMA disable/reset is consistent with the original
kernel's separately captured lost-interrupt recovery; the QEMU trace alone
does not identify its caller. The later UNIT ATTENTION and REQUEST SENSE are reset
consequences, not the first read's cause.

## Source-level explanation and handoff

The matching `next_dma_scsi_write` starts at the programmed address and
advances by fixed 16-byte steps. `next_dma_scsi_beat_fits` refuses a step
when fewer than 16 bytes remain before the limit. A start eight bytes past
a 16-byte boundary therefore reaches `limit - 8`, then stops without
completing or promoting the descriptor. The original driver's `dma.h`
explicitly permits four-byte-aligned starts and requires 16-byte-aligned
ends. The observed request satisfies that contract.

This identifies a QEMU DMA descriptor-progress defect in the pinned model;
the backend did supply the data, and no compiler change is justified by
this failure. It does not qualify a repair or establish all hardware beat
and FIFO semantics.

The QEMU workstream should first add a regression for a four-byte-aligned,
non-16-byte-aligned start with a 16-byte-aligned limit. A repair must handle
the initial partial beat while preserving descriptor completion/acknowledge
boundaries, FIFO tail flushing, short-window rejection, and memory bounds.
Qualify offsets 4, 8, and 12 as well as the aligned control, then repeat the
guest probe and original source-built fsck `-n`. Preserve the existing
uncommitted QEMU work. No original kernel or fsck workaround is proposed.

A draft qtest patch is preserved under
`/mnt/build/llvm/next-batch-20261020/multiuser/investigation/tail8-qtest-artifact/`.
It checks the main payload, adjacent poison guards, and the distinct padded
tail buffer. Its applicability was checked in a temporary copy; it was not
applied to the QEMU checkout, compiled, or run. It is a handoff artifact,
not a passing regression test.

An additional `./fsck-source -n /dev/sd0a` diagnostic was declined by the
original checker's mounted-read-write block-device guard (`CONTINUE? no`).
No confirmation or repair was supplied; this is not another fsck acceptance
pass. Screenshot: `fsck-block-diagnostic-first-20261021.png` in the candidate
guest directory.

Multiuser startup, disk-write persistence, and a complete source-built OS
remain open. The paired guests are paused with their artifacts preserved;
the shared compiler remains the validated `e6c809279524`.
