# IA-16 current status

_Last verified against the repository on 2026-09-02._

This page is an engineering status index, not release evidence. The only
release evidence is an acceptance archive bound to one exact candidate SHA.

## Active development checkpoint

The active numbered implementation branch is:

```text
feature/ia16-dogfood-unblock-56
```

The exact code-bearing checkpoint covered by the focused validation described
below is:

```text
a9f0b329267fdd800b567df8dc8ba9758c0297f5
```

That commit is a direct child of
`c1d1258042c4370b8724ae8e5d97ee034957a1cc`. A later documentation-only commit
may move the branch ref without changing the validated source; nevertheless,
release acceptance must always resolve and record the exact SHA it tests.

The branch remains a development checkpoint, not an accepted release. No
current full acceptance archive has established that an assertions-enabled
LLVM/Clang/LLD/MC build, focused and broad suites, the 1,800-cell matrix,
required foreign consumers, and all required runtime environments pass together
against one immutable commit.

## Closed immediate build blocker

An earlier hosted validation failed in `X86MCCodeEmitter.cpp` because the
wrapper instantiated `MCValue` without directly including
`llvm/MC/MCValue.h`. Branch 56 adds that complete-definition include and a
source-contract regression.

GitHub Actions run `33597953870` validated the exact branch-55 parent and patch,
verified every changed-file postimage, passed all 34 Python tests under
`llvm/utils/ia16/tests`, configured an assertions-enabled Release X86 build,
and completed all 470 build steps for `LLVMX86Desc`. In particular,
`X86MCCodeEmitter.cpp.o` compiled and `libLLVMX86Desc.a` linked successfully.
The retained artifact is `ia16-branch56-33597953870`, with archive SHA-256
`7ecd0745d51edd06f518b6f1286665baff68a602ce48d24c10034ff976910aae`.

This closes the immediate incomplete-type failure. It is not a substitute for
the full compiler-tool build or release suite.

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

## Remaining required validation

1. Cut one clearly named immutable candidate from the current implementation
   lineage and record its full SHA.
2. Complete a cold assertions-enabled LLVM/Clang/LLD/MC build from a clean
   checkout.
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
