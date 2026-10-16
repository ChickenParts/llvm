# Native original standalone boot acceptance plan (2026-10-15)

Continue #82/#97 with the compiler and original-input profile qualified in
`NeXTSTEPVolatilePointerAcceptance.md`. This is execution/qualification of
existing maintained targets, not permission to change original source or guest
state. Root owns builds/guests and integration; Luna xhigh audits the original
loader contract independently.

- [x] Verify shared compiler code cea88abe2584, the 60-input identity receipt,
  shared-built O1 standalone boot image and raw source-built ROM. Reuse existing
  Ninja builds. Freeze inputs in a fresh evidence prefix; preserve all old ones.
- [x] Run the maintained boot-network CMake/Ninja `peer-tests` target. Inspect
  existing peer protocol and original ROM/standalone source before launch.
- [x] Establish a fresh stock-ROM control for loading the rebuilt bootloader,
  then a fresh source-ROM candidate using the working MC68HC68T1 profile.
  Use pinned QEMU, disposable QCOW2 overlays, loopback-only socket networking,
  immutable stage images and no program deadlines. No source adapters, ROM or
  register/data patches, disk modifications or diagnostic injection.
- [x] Serve the exact shared-built MH_PRELOAD boot image as the first stage and
  the unchanged extracted `/sdmach` (SHA256
  77f92252faf0409bc42999ddb58af6b04512348d5949b51c960672cbb2eb274d) as second stage.
  Original `stand/boot.c` rejects MH_EXECUTE, so `/mach_kernel` NeXTSTEP3.1 is
  not a valid substitute. Do not rewrite either kernel's Mach-O header.
- [x] Capture original boot version/startup, first and second BOOTP/TFTP stages,
  loadable-byte transfer boundaries, and actual kernel execution. Distinguish
  loadable-segment handoff from full-file EOF and userspace/OS acceptance.
  If startup fails, use read-only observation/hardware breakpoints to locate
  the first failing boundary, reproduce it and file a deduplicated issue.
- [x] Record exact success/failure and final operator-paused states. Update
  maintained docs and #82/#97. Commit and immediately push all reviewable work;
  integrate by rebase after verified checks, without PR or merge.

The first accepted milestone is native source-built standalone startup and
unchanged-kernel handoff. Root filesystem/userspace, installed NeXTSTEP3.1,
source-built kernel and full OS remain separately qualified milestones. The
older adapted-source experiments in the build ledger are not reused as proof.

Result: see [native acceptance report](NeXTSTEPStandaloneNativeAcceptance.md).
Standalone startup and unchanged-kernel handoff pass. Network-root/userspace
remains unaccepted; the candidate reaches a network-configuration panic.
