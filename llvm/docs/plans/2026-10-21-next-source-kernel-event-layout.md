# Source-kernel event layout: partial runtime qualification

Related: #147, #98, #82. This is a standalone diagnostic, not a change to
WindowServer, the event driver, or their original headers. Full event and
desktop acceptance remains open.

## Pinned trial

- Guest: `/mnt/build/llvm/nextstep-bringup/guest-runs/event-abi-durable-20261021`.
  It owns a new thin disk child of the frozen `kernel-kmsg-20261020` image;
  the parent and original disk are unchanged. The trial is paused.
- QEMU SHA256:
  `ca60aba46273d8f905be522fc2d51ba55b53101477eb210b6a365eea9935faf5`.
- Source ROM SHA256:
  `b3edfa5182386b34c119bdcda3872d30671ce2d931074d23672270a2af5a193b`.
- Source mk108.1 kernel SHA256:
  `81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`.
  It includes only the previously approved allocator return correction.
- Diagnostic build: shared compiler, M68040, soft float, O0. The standalone
  build was updated while the shared toolchain was advancing; a per-object
  compiler revision was not captured for the initial build. After the trial,
  a fresh Ninja rebuild of both translation units with recorded, unchanged
  shared compiler `89418f755512` reproduced the executable byte-for-byte.
- Diagnostic SHA256:
  `8dc39d68da8fe6117e024e21764241ee693507be45f3ca0f171439454e60ba6c`.
  Sources and Ninja build are under
  `/mnt/build/llvm/next-event-abi-20261021`.

The source ROM booted `bsd mach.fix -s` to the retained disk-root shell.
The 45,708-byte diagnostic was transferred over the isolated TFTP network.
It uses original mk108.1 event headers and a separate SDK 3.1 layout probe.
No event port binding, cursor startup, event posting, or server execution is
part of this diagnostic.

## Observed checks

Opening the event driver takes console ownership, so visible shell output is
not a reliable result channel. Before opening `/dev/ev0`, this diagnostic
creates `/tmp/next-event-abi-20261021.log`, writes phase records directly, and
calls `fsync` after each record. A paused guest disk was converted to a scratch
raw image and read with the existing read-only `ufs-old.rb` parser at partition
offset 163840. Neither the parent nor the trial disk was mounted read-write
by the host.

The extracted log records:

| Operation | Observed result |
| --- | --- |
| `/dev/ev0` open | success |
| BSD status-return `mmap`, 8192-byte shared span | return 0 |
| Published `evVarsOffset` | 8, matching original header |
| Published `evGlobalsOffset` | 3956, matching original header |
| Original `EventGlobals.lleq` compile-time offset | 24 |
| SDK 3.1 `EvGlobals.lleq` compile-time offset | 74 |
| `vm_deallocate` | return 0 |
| Event-device close | return 0 |
| Reporting errors through primary report close | 0 |
| Primary report descriptor close | return 0 |

The 1036-byte extracted log is
`/mnt/build/llvm/next-event-abi-20261021/guest-final.log`, SHA256
`dbcfbcecf00af0615502d019545c698aa680aec9628404436e37e615b0e8c6e3`.
Two snapshots separated by resumed execution contain the same records.
The subsequent reproducibility evidence is in `pinned-rebuild.log` and
`pinned-compiler-{before,after}.txt` beside the extracted log. The tested
executable is also preserved as `trial-next-event-abi`.

## Qualification limits and next gate

The log ends after the primary report descriptor closes. Its later final
`RESULT` record is absent and the shell exit-status file has length zero.
The observations establish the operations listed above, but do not establish
complete diagnostic termination or final report durability. No hang, process
identity, compiler defect, or causal explanation for that incomplete ending
has been established. Preserve this distinction in downstream reports.

This trial uses the matching source mk108.1 kernel, not the retained NeXTSTEP
3.1 kernel. It therefore does not qualify the old consumer layout against the
newer retained driver. The SDK offset comparison remains header evidence.
Event port binding, context scheduling, screen/cursor registration, visible
desktop rendering, listener/client behavior, and full WindowServer acceptance
remain open. No source adapter or replacement header is justified by this
partial result.
