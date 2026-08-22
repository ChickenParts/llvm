# Workstation386 IA-16 toolchain snapshots

Workstation386 is a temporary project name for the 80386-oriented workstation
operating system.  Its 32-bit nucleus does not require the IA-16 compiler for
initial paging and scheduling work, but later bootstrap and compatibility
components do.

## Consumers

The first intended consumers are:

1. the IA-16 C second-stage BIOS loader;
2. firmware and option-ROM agents executed in a quarantined VM86 realm;
3. DOS packet-driver and redirector bridges;
4. protected-mode USE16 libraries, utilities, and transition thunks;
5. later DPMI and Win16 compatibility work.

The 32-bit ring-0 nucleus remains built with the normal X86 backend.  Native
segmented USE32 ABI work also belongs to the X86 backend and does not depend
on this convenience archive.

## Authority and retention

The source commit and
`utils/workstation386/build-ia16-toolchain-artifact.sh` are authoritative.
Binary snapshots are caches, not irreplaceable state.

The workflow provides two retention levels:

- pull-request and manually dispatched builds are retained as GitHub Actions
  artifacts for 90 days;
- tags matching `ia16-toolchain-v*` additionally create or update a durable
  prerelease and attach the archive plus its checksum.

Every archive contains:

- the source commit in `manifest.json` and `README.txt`;
- the Clang version and resource-directory version;
- smoke-tested target triples;
- per-file SHA-256 checksums;
- only the hosted tools needed to compile, inspect, and link IA-16 and IA-32
  freestanding components.

A Workstation386 repository should eventually pin a blessed snapshot in a
small lock file containing at least:

- source repository and commit;
- release tag or workflow run identifier;
- archive filename and SHA-256;
- target triples and memory models exercised by its acceptance tests.

## First point at which it becomes mandatory

M2 paging work, M3 task switching, and the initial ring-1 driver can continue
with the current assembly bootstrap.  The IA-16 toolchain becomes a required
build input when the bootstrap is rewritten as an IA-16 C second stage.  That
rewrite should happen before the BIOS VM86 realm is treated as production
infrastructure, so the same compiler and ABI helpers can build both sides of
the firmware boundary.

Native USE16, DOS bridges, DPMI, and Win16 are later hard dependencies.  They
must never rely on an unrecorded developer-local compiler build.

## Snapshot build

From the repository root on a Linux x86_64 host:

```sh
utils/workstation386/build-ia16-toolchain-artifact.sh
```

Useful overrides are `BUILD_DIR`, `OUTPUT_DIR`, `JOBS`, and `HOST_TRIPLE`.
The default build enables only the X86 target and the Clang and LLD projects,
then packages the compiler, linker, object tools, and Clang resource headers.

The smoke test currently exercises:

```text
ia16-pc-none-elf
ia16-pc-msdos
```

using an 8086 small-memory-model freestanding translation unit.  Acceptance
coverage should grow with the loader and compatibility ABIs rather than turn
this snapshot job into a full LLVM test matrix.
