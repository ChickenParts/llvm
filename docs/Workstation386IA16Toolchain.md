# Workstation386 IA-16 toolchain snapshots

Workstation386 is a temporary project name for the 80386-oriented workstation operating system. The 32-bit nucleus uses the ordinary X86 backend, while the boot and compatibility sides of the firmware boundary need the IA-16 target.

## When it becomes mandatory

M2 paging itself does not require IA-16 LLVM. The completed M2 debug image, however, leaves only 464 bytes of linked-resident headroom in the temporary 32 KiB fixed-sector kernel reservation. Significant M3 work must not depend on debug builds no longer fitting or on release-only size luck.

The IA-16 toolchain is therefore an immediate **M2.5 dependency**, before the hardware-task scheduler grows substantially. M2.5 splits the bootstrap into a minimal assembly boot sector and an IA-16 C second-stage BIOS loader that removes the fixed-sector kernel limit.

## Consumers

The intended consumers are:

1. the IA-16 C second-stage BIOS loader;
2. firmware and option-ROM agents executed in a quarantined VM86 realm;
3. DOS packet-driver and redirector bridges;
4. protected-mode USE16 libraries, utilities, and transition thunks;
5. later DPMI and Win16 compatibility work.

Native segmented USE32 ABI work belongs to the X86 backend and does not depend on this convenience archive.

## Authority and retention

The source commit and reproducible build script are authoritative. Binary snapshots are caches, not irreplaceable state.

Current provenance:

- source repository: `ChickenParts/llvm`;
- source branch: `ia16`;
- source pin: `0137a5c688cb4822956a09f3c00614375997fa71`;
- build script: `utils/workstation386/build-ia16-toolchain-artifact.sh`;
- artifact-builder branch: `agent/workstation386-ia16-toolchain-artifact`.

The workflows provide two retention levels:

- ordinary workflow artifacts retained for 90 days during active development;
- tags matching `ia16-toolchain-v*` publish a durable prerelease archive and SHA-256 checksum.

Every archive should contain:

- the source commit in a machine-readable manifest;
- the Clang version and resource-directory version;
- smoke-tested target triples and memory model;
- per-file SHA-256 checksums;
- only the hosted tools needed to compile, inspect, and link IA-16 and IA-32 freestanding components.

The Workstation386 kernel repository pins a blessed cache in `toolchains/ia16.lock.json`, recording source commit, release tag or run, archive filename and SHA-256, and the triples exercised by acceptance tests.

## Snapshot build

From the repository root on a Linux x86_64 host:

```sh
utils/workstation386/build-ia16-toolchain-artifact.sh
```

Useful overrides are `BUILD_DIR`, `OUTPUT_DIR`, `JOBS`, and `HOST_TRIPLE`. The default build enables only the X86 target and the Clang and LLD projects, then packages the compiler, linker, object tools, and Clang resource headers.

The smoke matrix includes:

```text
ia16-pc-none-elf
ia16-pc-msdos
```

using the small memory model. Before a snapshot is blessed for M2.5 it must also compile ordinary stack frames, address-taken locals, the loader's near/far pointer helpers, and BIOS transition wrappers. Acceptance coverage should grow with the loader and compatibility ABIs rather than turn this snapshot job into a full LLVM test matrix.

## Cross-turn rule

Build the pinned toolchain once, verify and archive it, and reuse that exact snapshot across work sessions. Do not rebuild LLVM every turn and do not commit the binaries into either source repository. If the cache disappears, the recorded source pin and build recipe must be sufficient to recreate it byte-for-byte or explain any host-toolchain variance.
