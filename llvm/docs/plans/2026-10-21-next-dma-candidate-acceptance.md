# Independent guest acceptance of the #214 DMA candidate

The NeXT QEMU workstream supplied an experimental, frozen descriptor-progress
repair. LLVM-side guest acceptance now passes the reduced read controls and
unchanged source-built fsck. A separate unchanged-userland multiuser trial
still fails. This does not qualify the full QEMU regression suite or a complete
source-built operating system.

## Exact candidate and original inputs

Candidate executable:
`/mnt/build/NeXT/llvm-dma-tail-20261021/candidate/qemu-system-m68k`

SHA256: `1f0731494eab842e1ce47afe4bf599a70b2847a1c695cdc3d7331056f97c5efa`.

The candidate provenance records source
`cab637bf03bbf43eb458ba2116cba65473b9063b`, the already-preserved composite
patch `356d89ff840b59578d2001f4dc30ffb8443c3d1ee39a4999924d431a798db571`,
and the additional alignment-aware DMA repair. Its compiled DMA source hash
was independently checked as
`b9bdab452830736a4ca4a4e589b954de261ec685510e7e5db2298fc568343f17`.
Captured candidate patch hashes:

- `candidate/working-source.patch`:
  `b015b4b20e6741caa94e2115a25fdb7fa94094d6bc3e5ab94103b4a3edbdb464`.
- `candidate-final.patch`:
  `839fd25f106ff655786271ab61952a39d2c26a209b21cc73767de380f5dc26f8`.

These identify this experiment; subsequent test-oracle or final integration
changes in the QEMU workstream require their own provenance.

Both new guests use separate thin children of the frozen
`kernel-kmsg-20261020/disk.qcow2` parent, SHA256
`df1d1f02339367ddf9d8a9c9a5ca9bc84df17f1ea181528083128ad742ecc8a7`.
They retain ROM v66, the existing M68040/64 MB/timing profile, and source
mk108.1 kernel SHA256
`81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`.
No original source, driver, retained userland, or shared compiler changes were
made for this replay. The accepted `ca60` QEMU executable and prior guests
remain preserved.

## Read and source-fsck trial

Guest: `/mnt/build/llvm/nextstep-bringup/guest-runs/dma214-repaired-20261021`.
Boot: `bsd mach.fix -s`. Standalone probes were built with recorded shared
compiler `89418f755512`, transferred by isolated TFTP, and read 2048 bytes from
`/dev/rsd0a` at logical block 168 (offset 172032).

| Buffer | Read result | errno |
| --- | --- | --- |
| `0x4024`, initial offset +4 | 2048 | 0 |
| `0x4028`, initial offset +8 | 2048 | 0 |
| `0x402c`, initial offset +12 | 2048 | 0 |
| `0x4020`, aligned | 2048 | 0 |
| `0x4022`, invalid +2 | -1 | 5 (expected original-driver rejection) |
| `0x7800`, read ends at an 8 KB page boundary | 2048 | 0 |

The original source-built fsck executable is unchanged, SHA256
`4dbc933f1bf0e0d49721da5f563b62f3aae412a42b33daec1c2ff0de04f54a65`.
`./fsck-source -n /dev/rsd0a` completes all five phases and returns status 0.
It reports that the mounted filesystem is dirty and should be rebooted without
sync. The test supplied no repair authorization; this is a read-only completion
result, not a clean-filesystem or write-persistence claim.

Screenshots: `dma214-read-controls.png`, `dma214-fsck-complete.png` in the
guest directory. The guest is paused.

## Separate multiuser trial

Guest: `/mnt/build/llvm/nextstep-bringup/guest-runs/dma214-multiuser-20261021`.
Boot: `bsd mach.fix`, with unchanged retained userland on its own new child.
Retained fsck reports `sd_state:8`, `CANNOT READ: BLK 415056`, and an unexpected
inconsistency. Startup returns to a single-user shell. Screenshot:
`dma214-multiuser-first.png`. This guest is also paused.

The failure is consistent with the previously isolated retained-fsck buffer
alignment incompatibility with the older source driver. This new trial did
not recapture the failing buffer address and does not independently establish
that precise cause. No fsck replacement or OS-source workaround was installed.

## Evidence and remaining gates

Local recipes, frozen fsck, probes, build log, compiler identities, artifact
hashes, candidate capture and `RESULT.json` are under
`/mnt/build/llvm/issue214-acceptance-20261021`.

The QEMU workstream still owns full SCSI-suite qualification, final review and
integration. Its reported baseline asynchronous test failures must remain
explicit. This guest result does not close those gates, the separate multiuser
failure, disk-write persistence, event/desktop acceptance, or complete OS
bring-up. No LLVM compiler workaround was needed for the DMA defect.
