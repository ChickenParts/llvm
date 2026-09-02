# IA-16 current status

_Last verified against the repository on 2026-09-01._

This page is an engineering status index, not release evidence. The only
release evidence is an acceptance archive bound to one exact candidate SHA.

## Active candidate lineage

The latest extant numbered implementation branch is:

```text
feature/ia16-dogfood-unblock-55
c1d1258042c4370b8724ae8e5d97ee034957a1cc
```

That commit is a development candidate, not an accepted release. No current
full acceptance archive has established that its assertions build, focused and
broad suites, 1,800-cell matrix, required foreign consumers, and all required
runtime environments pass together.

## Known immediate blocker

The latest retained hosted validation reached the full compiler-tool build
after the Clang target layer compiled, then failed in
`X86MCCodeEmitter.cpp`: the wrapper instantiated `MCValue` without directly
including `llvm/MC/MCValue.h`. The source must include the complete definition
and the entire build must be rerun; a header-only/source-contract check is not a
substitute for that build.

## 86Box status

86Box is the project's required full-system release gate and may substitute for
a mandatory physical-PC smoke test. The retained
`diagnostics/ia16-86box-runtime-67` record does **not** satisfy that gate: it
references a missing branch and records checkout identity, prerequisites,
emulator setup, configure, build, image generation, controls, and execution as
skipped. A new run must be pinned to the actual candidate SHA and retain its
configuration, firmware hashes, disk-image hashes, command line, textual
capture, and deterministic result marker.

Physical hardware is optional supplemental evidence. An absent physical run is
non-blocking; a configured physical run that fails is release-blocking.

## Required next validation

1. Cut one clearly named immutable candidate from the current implementation
   lineage.
2. Complete an assertions-enabled LLVM/Clang/LLD/MC build from a clean checkout.
3. Run the focused and broad IA-16/X86 suites and the one-million-case segmented
   memory model.
4. Complete all 1,800 matrix cells with schema-3 retained evidence.
5. Run the required Open Watcom/WLINK, JWlink, MASM/Microsoft LINK, and GNU
   binutils consumer gates.
6. Run DOSBox-X, QEMU, and a pinned 86Box full-system configuration.
7. Review the complete archive before fast-forwarding the accepted tree into
   `ia16`.

See `IA16RepositoryCleanup.md` for the branch and evidence cleanup that should
follow acceptance.
