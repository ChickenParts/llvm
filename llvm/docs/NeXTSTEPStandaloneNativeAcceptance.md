# Native standalone bootloader acceptance (updated 2026-10-17)

## Disk-root follow-up (2026-10-17)

The same frozen LLVM-built ROM and standalone bootloader now reach an
interactive original disk-root shell through the retained Mach 2.2 kernel.
No compiler, peer, firmware or original-source changes were needed. The
previous network-root panic is bypassed through the original documented boot
interface, not by altering kernel state:

1. Start a fresh MC68HC68T1 guest with a disposable original-disk overlay and
   the same pinned QEMU, frozen ROM, `boot` and `sdmach` images listed below.
2. At the ROM monitor, enter `b en -as`. The kernel prints `init arg: -as`.
3. At `root device?`, enter `sd0`. The kernel mounts the local root and reaches
   `Singleuser boot -- fsck not done`, then the `#` shell prompt.
4. `echo LLVM-BOOT-DISKROOT-20261017` prints that marker; `pwd` returns `/`.
   `uname -a` reports `uname: not found`; it is not counted as a passing test.

Original `NeXTROM/boot/boot.c` preserves trailing flags as `mg_boot_arg`;
`NeXTMach/mk-108.1/next/machargs.c` implements `-a` (ask root) and `-s`
(single user); `next/swapgeneric.c` accepts `sd0`. The fresh observed kernel
prompt independently confirms this path in the retained `mk-108.28` binary.
The earlier plain `b en` run selected `en0` as root, which requires additional
network-root configuration. Its failure does not block this local-root path;
the all-zero displayed MAC and network-root services remain unqualified.

The new packet capture again contains byte-identical acknowledged prefixes:
boot ACK 114 covers 58368 bytes (required end 58092); kernel ACK 1249 covers
639488 bytes (required end 639136). Neither transfer reaches full-file EOF.
The maintained Ninja peer checks pass 12 runs / 1483 assertions with zero
failures/errors/skips. Frozen image, emulator and base-disk pins were rechecked.
No full LLVM rebuild or compiler regression rerun was necessary.

Evidence: `/mnt/build/llvm/next-disk-root-20261017/` contains `RESULT.json`,
`PACKETS.json`, parser, peer log and fresh test log. The owned guest directory
is `/mnt/build/llvm/nextstep-bringup/guest-runs/next-disk-root-rom-20261017/`,
including launch configuration, immutable ROM copy, packet capture and
`startup.png`, `root-prompt.png`, `shell-confirmed.png`. The guest was
operator-paused after the successful commands. There was no program deadline,
source/header/ROM patch, diagnostic injection or guest register/data write.
Ordinary filesystem effects remain confined to its disposable overlay.

This accepts a **mixed source/binary single-user boot**: LLVM-built original
ROM and standalone, retained original kernel and userspace. It does not accept
a source-built Mach kernel, full userspace compatibility, multi-user startup,
WindowServer/desktop, network root or the MCS1850 RTC profile (#125). Next is
kernel source/configuration and generator inventory for an external CMake/Ninja
build; original source defects and missing runtime inputs remain explicit.

## Initial handoff qualification (2026-10-15)

The unchanged-source LLVM-built standalone bootloader executes through its
network loader and hands off to the original Mach 2.2 kernel under both a stock
ROM and the unchanged-source LLVM-built ROM. This accepts standalone startup,
loadable-segment transfer and kernel handoff, not network-root/userspace boot or
an entirely rebuilt operating system. No compiler changes were needed in this
acceptance batch.

## Qualified inputs and profile

The shared compiler is `cea88abe258490937e48481f2edda5f321d013a8`, at
`/mnt/build/llvm/metachicken-llvm`. The O1, no-inline firmware profile and
60 original-input identity checks are those qualified in
[NeXTSTEPVolatilePointerAcceptance.md](NeXTSTEPVolatilePointerAcceptance.md).
Original C/header/assembly inputs, ROM bytes and guest registers/data were not
patched; the previously authorized version-string Git suffix remains the sole
source-edit exception. The maintained network peer serves the frozen images
without header changes or diagnostic injection.

| Image | Bytes | SHA256 |
| --- | ---: | --- |
| LLVM-built standalone `boot` | 67852 | `612bb6aedfe083d0010dd8179565368390c3a2c955792e3084d24d269add8dc0` |
| LLVM-built raw `mon.bin` | 131072 | `b3edfa5182386b34c119bdcda3872d30671ce2d931074d23672270a2af5a193b` |
| Original extracted `/sdmach` | 722953 | `77f92252faf0409bc42999ddb58af6b04512348d5949b51c960672cbb2eb274d` |

`sdmach` is retained original Mach 2.2 (`mk-108.28`), not a source-built kernel.
Original `stand/boot.c` requires MH_PRELOAD and examines the first two load
commands. The installed NeXTSTEP 3.1 MH_EXECUTE `/mach_kernel` is incompatible
with that loader; neither kernel header was rewritten.

Both guests use the pinned NeXT QEMU binary (SHA256
`ca60aba46273d8f905be522fc2d51ba55b53101477eb210b6a365eea9935faf5`),
MC68HC68T1, M68040, 64 MB RAM, fresh disposable overlays of the pinned original
disk and loopback-only socket peers. The control uses stock v66 firmware; the
candidate uses the exact source-built ROM above. The console command is `b en`.
No program deadline was imposed. Existing QEMU provenance is retained; this
experiment does not claim a new clean QEMU build.

## Observed boundaries

Both guests pass POST, request `boot82`, execute the rebuilt standalone image,
request `sdmach` in a second BOOTP/TFTP stage and execute the kernel. The visible
Mach banner and device initialization independently establish kernel execution;
the second-stage protocol establishes standalone startup even though the later
kernel screen overwrites its banner.

| Transfer, identical in both guests | Last DATA sent | Last ACK | Acknowledged bytes | Required loadable file end |
| --- | ---: | ---: | ---: | ---: |
| `boot82` | 115 | 114 | 58368 | 58092 |
| `sdmach` | 1250 | 1249 | 639488 | 639136 |

A Ruby parser checks every acknowledged block against the frozen image and
requires a contiguous prefix covering the original loader's TEXT/DATA file
ranges. Neither complete file reaches TFTP EOF. The loaders stop after the
needed segments; trailing linker metadata is not required for this handoff.
Sending the next DATA block is not an acknowledgement of that block.

The stock control reaches the kernel's network-configuration prompt with
`root on en0`. The source-ROM candidate reaches SCSI/disk and other device
initialization, then reports disabled/unconnected networking,
`initrootnet: autoaddr failed`, and `panic: (Cpu 0) whoami: initrootnet failed`.
Its displayed Ethernet address is all zeroes. This does not establish the cause
of the configuration difference or a new LLVM defect. Network-root services
were not provisioned. Both guests were operator-paused after evidence capture;
no kernel state was changed to force disk-root selection.

## Evidence and checks

Fresh evidence lives at `/mnt/build/llvm/next-boot-native-20261015/`:
`INPUTS.json`, frozen read-only `inputs/`, `PACKETS.json`, `RESULT.json`,
`verify-captures.rb`, `record-result.rb`, peer logs and the CMake/Ninja helper
build. `RESULT.json` records launch/capture/screenshot hashes and confirms both
final paused states. Guest directories beneath
`/mnt/build/llvm/nextstep-bringup/guest-runs/` are
`next-boot-native-control-20261015` and `next-boot-native-rom-20261015`;
each contains POST/handoff screenshots, launch configuration and packet capture.

Fresh maintained check:

```
ninja -C /mnt/build/llvm/next-boot-native-20261015/peer-build peer-tests
```

Result: 12 runs, 1483 assertions, zero failures/errors/skips. Frozen image
identities, exact acknowledged prefixes, required segment coverage and both
paused guest states also pass their Ruby checks. Existing compiler regression
results are documented in the prior acceptance report; no compiler rebuild or
new compiler regression run was needed for this image-only experiment.

## Remaining acceptance

- Disk-root single-user smoke acceptance is now recorded above. Broader
  userspace compatibility and network-root provisioning remain separate; the
  historical kernel and current userspace are not assumed fully compatible.
- Inventory/build the Mach kernel and drivers with the external CMake/Ninja
  overlay; this experiment executes a retained kernel.
- Preserve #125 for the separate MCS1850 RTC POST failure; this run qualifies
  MC68HC68T1 only.
- #82/#97 remain open for runtime/SDK closure, broader source builds, the
  component inventory and complete OS acceptance. Historical source-adapted
  results remain superseded.
