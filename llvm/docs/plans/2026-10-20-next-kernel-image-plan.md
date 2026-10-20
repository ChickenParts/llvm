# Original NeXT RELEASE kernel image

Continue #82/#97 after completing #183. The qualified checkpoint contains
250 selected C objects, three assembly objects, generated ioconf, locore, and
the original-order FPSP relocatable aggregate. The acceptance checkpoint below records the subsequent executable and boot results.

1. Extend the external CMake/Ninja kernel overlay with the original
   `conf/newvers.sh` recipe, executed only in an owned RELEASE output directory.
   Preserve all four original version inputs and `vers.suffix`. Append a clearly
   identified LLVM Git revision to the generated version string, the sole
   user-authorized source edit, with an explicit 128-byte array size guard.
2. Compile original `next/swapgeneric.c` with the existing RELEASE profile and
   copy its object byte-for-byte to `mach.swap`. Compile `vers.o` with that same
   profile. Retain source and generator identity checks.
3. Parse the verified generated Makefile's literal `OBJS` order. Link
   `locore.o`, every selected object in that order (FPSP last), `ioconf.o`,
   `vers.o`, and `mach.swap`, without libraries, replacement symbols, omitted
   inputs, or source adapters:

   ```text
   ld64.lld -arch m68k -static -preload -e _start
     -segaddr __TEXT 0x04000000 -segalign 4 ... -o mach.sys
   ```

4. Qualify provenance, entry, big-endian MC68040 Mach-O MH_PRELOAD header,
   segment order, addresses and extents, alignment, and unresolved-symbol
   closure. Keep static image qualification separate from boot acceptance.
   Real link failures must remain visible and become compiler/linker findings;
   do not suppress them or patch the original kernel.
5. Review, test, commit and immediately push the overlay changes; integrate
   tested work through rebasing. Record actual results in #82/#97. A kernel
   boot attempt follows only when the linked image passes inspection.

The original recipe audit is retained at
`/mnt/build/llvm/kernel-closure-20261018/KERNEL-LINK-PLAN.md`.
Reuse `/mnt/build/llvm/kernel-scoped-20261018/consumer`; its current compiler
identity is intentionally pinned by MIG/offset receipts. Do not switch that
consumer's compiler merely because the canonical shared compiler is newer.

## Acceptance checkpoint (2026-10-20)

The complete original RELEASE image now builds through the maintained external
CMake/Ninja targets. With compiler `b9c53d2f426b`, `mach.sys` is a 1,444,524-byte
M68040 MH_PRELOAD at the original `0x04000000` entry, with zero undefined symbols,
original object order, and no substitute libraries. All 809 inventoried original
inputs match their source hashes. The version preserves the original build text
and appends `+b9c53d2f426b`.

Image SHA256: `97fa9b285029e671dddf49138b69894aa2fbba909666739eee1b864011834c0c`.
Static receipt and build log:
`/mnt/build/llvm/next-batch-20261020/k/kernel/RELEASE/mach.sys.receipt.json` and
`/mnt/build/llvm/next-batch-20261020/canonical-kernel-image-build.log`.

The image was staged as `/mach.llvm` in an owned disk overlay and extracted again
to verify its hash. ROM command `bsd mach.llvm -s` enters the source-built kernel
but QEMU aborts in `_rtc_real_blkread` at `0x040b09a8`: SR `0x32e0`, MSP zero,
fault address `0xfffffffc`. Visible source-kernel startup and root acceptance
remain open under [#211](https://github.com/ChickenParts/llvm/issues/211).
The retained original disk kernel boots to a shell with the same emulator;
that establishes a baseline only.

Investigation traces a 16-bit SR inline-assembly output into a 32-bit `int`
memory slot, followed by restoration from its untouched halfword. Archived
compiler probes distinguish register-declared outputs from ordinary locals.
Do not infer a general compiler fix from the asm template or change the
original sources. Preserve this image and its provenance while investigating
an empirically qualified compatibility policy.

The shared compiler has since advanced incrementally to `b15a374c1b83` with
623/623 regression tests passing and maintained IA16/M68k builtins targets
successful. That rollout does not change the image's recorded b9 provenance.

## Register-output qualification and second boot

The existing default-off `-fgnu-register-asm-outputs` mode fixes the RTC/SR
failure when included in this kernel's explicit `NEXT_KERNEL_C_FLAGS` profile.
No compiler semantic extension or original-source edit was needed. Archived
GNU probes show why the storage specifier matters: register-declared `int`
outputs with `=dm` select data registers at O0/O1; ordinary locals can select
memory. The existing mode deliberately applies only to its documented
register-local cases. Its three maintained tests pass.

With shared compiler `b15a374c1b83`, freshly target-executed original generators
again return six zero statuses; receipts verify 107 offset inputs and 64 MIG
outputs. The rebuilt RELEASE image is 1,447,132 bytes, SHA256
`32d88fce0df26847a25169f8304ebfaaf51e05924b118c1007c021c725e72689`.
It passes strict image validation and the staged `/mach.reg` file hash matches.

ROM command `bsd mach.reg -s` now visibly prints the source kernel's NeXT Mach
2.0 version with `+b15a374c1b83`, initializes memory, SCSI and Ethernet, and
selects root sd0. It subsequently panics with an MMU invalid descriptor at
address `0x18`, PC `0x040b1c36` in `bcopy_common`, called from early Mach IPC.
[#211](https://github.com/ChickenParts/llvm/issues/211) is closed; this distinct
runtime gate is tracked in [#212](https://github.com/ChickenParts/llvm/issues/212).
Full kernel/root acceptance remains open.

The paused guest and screenshot are under
`/mnt/build/llvm/nextstep-bringup/guest-runs/kernel-register-20261020/`;
`register-kernel-first.png` records the source version and complete visible
panic. The earlier b9 image and receipts are preserved under
`/mnt/build/llvm/next-batch-20261020/kernel-b9-first-boot/`.

## Approved source correction and single-user acceptance (#212)

Bryce explicitly authorized the one-line `return kmsg;` correction in original
`kern_msg_allocate`. It is available as the default-off
`NEXT_KERNEL_KMSG_RETURN_FIX=ON` option, committed in `62f0e5b55385`. The
hash-pinned helper creates a build-owned corrected copy; all 809 archived
inputs stay unchanged. The image receipt includes the corrected source and its
original/corrected hash and authorization receipt. No other source correction
or compiler compatibility policy is introduced.

The rebuilt image (overlay `62f0e5b55385`, compiler `6ff49993d610`) is
1,447,132 bytes, SHA256
`81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`.
It passes strict MH_PRELOAD checks with zero unresolved symbols. Fresh
original generator execution has six zero statuses, 107 offset inputs and 64
MIG outputs. The extracted guest `/mach.fix` file matches the image hash.

Named boot `bsd mach.fix -s` now reaches a working single-user shell. The
screen shows the source kernel's NeXT Mach 2.0 version and `+62f0e5b55385`;
`echo NEXT-SOURCE-KERNEL-PASS`, `ls /`, and `sync` execute successfully.
The owned guest is paused at this checkpoint. Its host audio backend is disabled
with `QEMU_AUDIO_DRV=none`; the retained-kernel baseline also booted successfully
with that setting. CPU/ROM/disk/timing arguments are recorded in `launch.json`.

Evidence: `/mnt/build/llvm/next-batch-20261020/issue212/ACCEPTANCE.json` and
`/mnt/build/llvm/nextstep-bringup/guest-runs/kernel-kmsg-20261020/corrected-kernel-shell-pass.png`.
This closes the specific #212 kernel boot gate. The disk userland is retained;
complete source-built OS and graphical acceptance remain under #82/#97.
