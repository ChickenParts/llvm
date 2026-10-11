# Source-ROM RTC and SCSI acceptance, 2026-10-11

The combined output-only adapters for #125 and #126 restore the default
NeXT Cube ROM POST and disk-root boot. The original source archive, SDK,
QEMU executable and backing disk are unchanged. This is an O1 source-built
ROM booting the disk's historical Mach 2.2 mk-108.28 kernel and userspace;
it is not an acceptance claim for a source-built OS or NeXTSTEP 3.1 kernel.

## Root causes and maintained checks

The RTC POST poll used the old chip's `RTC_SEC` register (`0x20`) on the new
MCS1850, where that address is the seconds counter's high byte. The guarded
`pot/POT.c` adapter reads `RTC_STATUS & RTC_NEW_CLOCK` and selects `RTC_CNTR3`
(`0x23`) for the new chip or `RTC_SEC` for the old chip. It retains the
original delay and retry limit. Model checks demonstrate the original
new-chip timeout and both adapted chip paths; an O1 object check verifies
the selected addresses. Live default-chip POST now reports
`System test passed`. The optional old-chip guest profile has not been
accepted: its display was blank before a comparable baseline was established.

The SCSI code used nonvolatile register pointers. O1 coalesced two FIFO
reads, reusing CHECK CONDITION status `2` as the completion message `2`.
A debugger observation of the comparison ROM found status and message both
`2`, with one byte still in the FIFO after completion processing. The
guarded adapter qualifies exactly seven `s5rp` declarations as pointers to
volatile registers. Maintained source and O0/O1 object tests require separate
FIFO reads and reject changed original inputs.

Original source fingerprints:

- `pot/POT.c`: `6c9f7662e77483822f2271e173ce1ecf108996f48835221d4b0ea6a8cdf7b3aa`
- `dev/sc.c`: `f7f87c223b7308b33505299f89e6e13e3505c8aeb69bb27364b1478c112fc4c4`

## Frozen build and runtime evidence

Build: `/mnt/build/llvm/issue126-scsi-20261011/rom-o1`, overlay
`b54ffe8a4d58`, shared compiler revision `b33bc4d9987b`.

```sh
ninja -C /mnt/build/llvm/issue126-scsi-20261011/rom-o1 -j8 rom-package helper-tests
```

The final verification log records 100 tests, 580 assertions, zero failures,
errors or skips. The package has 128624 allocated text/data bytes within
the 131072-byte RELEASE040 MEGABIT allocation. CRC and S-record package
checks pass. `mon.bin` SHA-256:
`f5dcd8c5356d77c8e28a8d94a4ee527b7aee63193e7398b0477baa6f37661449`.

Both comparison and candidate use the same frozen QEMU
`cab637bf03bbf43eb458ba2116cba65473b9063b` executable, SHA-256
`ca60aba46273d8f905be522fc2d51ba55b53101477eb210b6a365eea9935faf5`,
`next-cube`, M68040, 64 MB, and the default MCS1850 RTC. Each uses its own
disposable QCOW2 overlay over `next-old.img`, also QCOW2. The original disk's
SHA-256 remains
`1828eac6839743346d9874c7902f4d6c98993d4717ae29381dc9bc4db4349cf1`.

Evidence under `/mnt/build/llvm/issue126-scsi-20261011/`:

- `final-verification.log`: final Ninja/helper checks.
- `fixed-post.png`: combined ROM passes full POST.
- `corrected-baseline-repeat.png`: comparison ROM repeatedly reports
  `SCSI Unexpected msg:2` on the correctly configured disk overlay.
- `current-fixed.png`: candidate reaches `root on sd0`, clean filesystem,
  `syslogd`, RPC/network startup and `netinfod`.
- `single-user-command.png`: a fresh candidate guest booted with
  `b sd(0,0,0) -s` reaches the disk's root shell and executes
  `echo NEXT126_ROM_SHELL_OK`, printing that marker and returning to its
  `#` prompt. Its receipt is in `guest-runs/next126-single-user-20261011/`.
- `runtime/check-condition.log`: the comparison ROM's status/FIFO observation;
  no debugger FIFO read was performed.
- `rom-o1/rom/RELEASE040/package/package-receipt.json`: package hashes,
  allocations and original recipe fingerprints.

Guest launch receipts are under
`/mnt/build/llvm/nextstep-bringup/guest-runs/next126-corrected-{baseline,fixed}-20261011/`.
The earlier custom test overlays mistakenly declared the QCOW2 backing disk
as raw and produced `Bad version 0x514649fb`. Those launches are invalid for
disk acceptance and were replaced with fresh overlays using `-F qcow2`.
The maintained `guest.rb` already uses the correct backing format; no QEMU
or maintained guest-helper change was required.

## Remaining gates

Normal multiuser startup currently waits at `netinfod`; a fresh single-user
boot accepts a root-shell command without debugger intervention. Multiuser
login, graphical desktop, complete device behavior, installed NeXTSTEP 3.1 kernel
compatibility and a complete source-built OS remain separate gates. #82 also
retains full original PROF/libsys_p work and expanded library/runtime coverage.
The broader OS and WindowServer workstreams remain #97 and #98.

After integration at `d990b84f5e5b`, the shared source was rebased to that
revision and the maintained compiler/tool Ninja targets updated in 27
incremental actions. `clang --version` reports that revision, the IA16
driver still queries its maintained builtins archive in the shared resource
directory, and a subsequent Ninja dry run reports no work to do. The log is
`/mnt/build/llvm/issue126-scsi-20261011/shared-incremental-update.log`.
