# Source-built fsck deployment and event replay

Follow-up to #97, #147 and #214. These experiments preserve the original
sources and prior trials. The matching source-built fsck advances a fresh
boot past the retained binary's alignment rejection. A controlled event
replay now produces a durable PASS report and no live fixture process.
Full multiuser, event-delivery and desktop acceptance remain open.

## Retained-fsck rejection recaptured

On the repaired QEMU candidate (SHA256
`1f0731494eab842e1ce47afe4bf599a70b2847a1c695cdc3d7331056f97c5efa`),
the existing hardware breakpoint at `0x040f01e2` stops before the original
driver writes `SDSTATE_UNIMPLEMENTED`. Guest code is unchanged.

The retained `/usr/etc/fsck -n /dev/rsd0a` request has:

- `sd_addr = 0x03ffde52`, two modulo four;
- `sd_bcount = 2048`;
- READ(10) for the alternate-superblock read at fsck block 415056;
- extracted CDB control byte zero.

The original `nextdev/sc.c:547-555` rejects non-four-byte-aligned starts
before issuing DMA. This confirms the retained fsck/source-driver contract
mismatch on the repaired emulator. Neither changing QEMU nor relaxing the
kernel guard is an appropriate resolution of this request.

Capture and decoded fields:
`/mnt/build/llvm/issue214-acceptance-20261021/repaired-retained-fsck-reject.json`.
Its guest, `dma214-multiuser-20261021`, remains debugger-stopped; the hardware
breakpoint was removed after capture.

## Deploy the original source-built component

In a new thin child, `sourcefsck-multiuser-20261021`, the already-qualified
unchanged source-built fsck was transferred, the retained binary preserved as
`/usr/etc/fsck.ns31`, and the built executable installed at `/usr/etc/fsck`.
Guest `cmp` returns zero. Read-only host extraction of the installed file
independently reproduces SHA256
`4dbc933f1bf0e0d49721da5f563b62f3aae412a42b33daec1c2ff0de04f54a65`.
No source or startup script was patched.

Exiting the initial single-user shell reaches NetInfo, but that route skips
the boot-time check and is not itself acceptance of the disk-check gate.
The paused installed image was therefore converted into a frozen independent
QCOW2 checkpoint. `qemu-img compare` confirms it is identical to the raw
snapshot used for file extraction; the temporary raw copy was then removed.

A new child, `sourcefsck-coldboot-20261021`, boots `bsd mach.fix`. The actual
boot-time check runs instead of the immediate retained-fsck failure. It
reports correcting two inode block counts in this disposable child; the
later startup capture reports `/dev/rsd0a: file system clean: skipping check`
and proceeds to the NetInfo stage. Both source-fsck trials are now paused.
Normal startup writes are confined to these experiment children. The
original retained disk and earlier frozen parent are unchanged.

This clears the observed disk-check startup gate using the maintained
original-source component. It does not establish a login prompt, desktop,
general disk-write persistence, or a complete source-built userspace. NetInfo
startup is the next observed stage, not a diagnosed compiler fault.

A subsequent configured-layout process capture identifies the foreground
child as `lookupd` (PID 84, parent startup shell PID 17). `netinfod`, `nibindd`,
`portmap` and `syslogd` are already running. Thus the last visible `netinfo`
label must not be described as proof that NetInfo itself is blocked. No cause
for the pending lookupd startup has been established. The capture is
`next-sourcefsck-deployment-20261021/coldboot-processes.json`.

Deployment receipt and screenshots:
`/mnt/build/llvm/next-sourcefsck-deployment-20261021/RESULT.json`.
Guest directories are under `/mnt/build/llvm/nextstep-bringup/guest-runs/`.

## Controlled event replay on repaired QEMU

The `event-abi-repaired-20261021` guest is a fresh child of the same original
frozen parent as `event-abi-durable-20261021`. It retains the same source ROM,
source kernel, launch profile and byte-identical standalone diagnostic
(SHA256 `8dc39d68da8fe6117e024e21764241ee693507be45f3ca0f171439454e60ba6c`).
Only the QEMU executable changes to the repaired candidate above.

The extracted report now contains 1149 bytes, including:

```text
RESULT PASS report_write_errors=0 report_first_errno=0
phase=report_backup_close pending result_in_exit_status=0
```

It retains the successful event-device open/map, original-header offsets
8/3956, unmap and device close checks. The earlier 1036-byte report lacked
these final records. This favors an emulator-version-specific effect, but
does not isolate the exact old-QEMU execution or writeback path.

Read-only debugger capture uses configured mk108.1 layouts and verifies
task/thread/utask back-pointers. `allproc` is followed through `p_nxt` at +8,
and Mach task queues store thread base pointers directly. The live list
contains `sh`, `kern_loader`, `mach_init`, `init`, and `kernel idle`, with no
live fixture process. The shell's thread waits on `_cons` (`0x04134718`),
with saved user PC `0x10852`. This replaces the earlier unqualified process
identity and rules out treating the stopped CPU's idle PC as a fixture hang.

The shell exit-status file is empty. A subsequently requested shell marker
file is also empty, so neither shell command status nor final marker
durability is claimed. The fixture's pending-close record alone does not
confirm the final backup close result. No source patch is justified by this
remaining limitation.

Evidence: `/mnt/build/llvm/next-event-abi-20261021/REPAIRED-RESULT.json`,
`repaired-event.log`, and `repaired-processes-verified.json`. The guest is
paused. Event port binding, scheduling, cursor/screen registration and full
original WindowServer acceptance remain #147/#98 gates. The separate legacy
Mach port compatibility closure remains #140.
