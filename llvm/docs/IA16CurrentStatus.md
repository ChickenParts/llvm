# IA-16 current status

_Updated 2026-10-30 (UTC); earlier acceptance records are retained below._

This is an engineering index, not an acceptance certificate. A workflow's
success or failure must be read together with its candidate SHA, stage results,
and preserved logs. A successful build is not a successful release suite.

## Completed all-model DOS runtime (#276)

The maintained DOS runtime now supports tiny, small, medium (far code), compact
(far data) and large (far code and data). Native, Full LTO and Thin LTO work
through both normal Clang-driver and direct LLD links, with matching startup,
Newlib/libgloss/libm and compiler-rt builtins for every model.

The public source pins are
[LLVM `dc066c0237d4`](https://github.com/ChickenParts/llvm/commit/dc066c0237d403834601cd94f4da82d11877846a)
and [ia16-newlib `259e74f44`](https://github.com/ChickenParts/ia16-newlib/commit/259e74f44fd779df21198f8dc92fedd44cce69f1).
Use the current Newlib
[`metachicken` build instructions](https://github.com/ChickenParts/ia16-newlib/blob/metachicken/libgloss/ia16/README.clang-build.md),
the [current runtime/profile recipe](IA16DOSRuntime.md#current-all-model-handoff-276),
and [SharedBuild.md](SharedBuild.md#ia-16-compiler-rt-builtins). Generated profiles
use ordinary driver links and model-specific archive queries instead of a
hardcoded builtins path.

Qualification passed 60 logical helper/runtime scenarios through 25 distinct
executions under verified Intel 8086 emulation in 86Box, with exact image,
output, argument, environment and DOS-exit checks. Medium/large execute more
than 64KB of live code; compact/large use more than 64KB of live data and heap
allocations. Separate tests cover complete 65536-byte (64KB) static objects.
These results establish the emulated 8086 gate, not physical-hardware testing.

The historical tiny/small runtime acceptance closed #37; #241 and #243 later
repaired their recorded snapshots. Those immutable prefixes retain their
original limits and do not acquire #276 far-model support. The older compiler
and consumer checkpoints below likewise retain their original scope.

The active expansion roadmap is `IA16WatcomParity.md`. Broader Watcom parity
and 32-bit DOS/DPMI support are separate from these completed acceptance gates.

## Completed issue-26 acceptance checkpoint

The exact successor candidate is
`2ec3c6ac5b82b8bb17311c8141072fba97820104`, on
`work/ia16-private-isr-build-20260911`. Its Clang SHA-256 is
`8a8aacca06f00ec69ba445a522368121b0bbd16a8a29219e01f19dc52df5c343`.
The immutable tool bundle is `/mnt/build/ia16-tools-2ec3c6`.

Real-tool results for that candidate:

- All 1,800 schema-3 compiler matrix cells pass.
- Broad X86 regression suites: 6,389 passes, 15 expected failures, no
  unexpected failures.
- IA16 CodeGen, MC/object, Clang and linker/archive suites pass, as do
  segmented-memory properties and arithmetic execution with negative controls.
- Required WLINK, JWlink, genuine Microsoft LINK, GNU binutils, DOSBox-X,
  QEMU and 86Box consumer gates pass. GNU testing covers the recorded near
  relocation/link lane; it does not establish GNU support for every SEGELF
  extension.
- Physical hardware was not configured and remains optional.

The original strict report records 24 passes and one failed 86Box inventory
hook. That report is preserved unchanged. The replacement 86Box hook then
compiled fresh positive and negative OMF objects with the same pinned Clang,
linked both with genuine Microsoft LINK 5.60.339, verified the exact executable
bytes in the boot image, and executed them in an 8088 guest. The decoded CGA
screen contains the expected OK marker, expected negative FAIL marker, and
final DOS prompt in order. This is execution evidence, not a search for marker
strings embedded in RAM. The corrected hook completed with status PASS.

Retained archives and SHA-256 checksums:

| Evidence | Archive | SHA-256 |
| --- | --- | --- |
| Matrix | `/tmp/ia16-release-2ec3c6.tar.gz` | `0cc7ff9dab5d7a49f33a438ff304a1af11481126bfcacc78e94a41120481733e` |
| Original strict run | `/mnt/build/ia16-strict-2ec3c6-20260914.tar.gz` | `6e70a5bceb69fedb93a77aefeafe1fa15c0a6693e99c144b11893e9c5a2471c2` |
| 86Box resolution, broad suites and arithmetic | `/mnt/build/ia16-acceptance-2ec3c6-completed.tar.gz` | `ddb78526ececddca1b0bf485288e037987ae65ed4219b258c523955aff3d5b74` |

The original Actions artifact is retained locally at
`/mnt/build/ia16-retained-ci/ia16-branch57-focused-33615454518.zip`, with its
original checksum recorded below, before its September 16 expiry.

This closes the compiler/consumer acceptance scope of issue #26. Private-stack
consumer acceptance (#30) is recorded below. The hosted DOS runtime/sysroot
(#37) was a separate gate at this checkpoint and has since closed as recorded
in `IA16DOSRuntime.md`. The tested feature candidate includes private-stack
changes; this report does not claim that those consumer gates passed or that
all feature commits have been integrated into `metachicken`.

## Completed issue-30 private-stack consumer acceptance

Compiler-owned private interrupt stacks and tail chaining are integrated in
`metachicken` as `193ae63b7961`, with the maintained runtime fixture in
`b9317359a6d1`. The integrated production code matches the tested feature tree.
Eight focused Clang/LLVM private-stack regressions pass after integration.

The compiler runtime fixture passed 24 normal, 24 tail-chain and 24 deliberate
negative-control lanes. Each checks the expected marker and emulator exit;
results are retained under `/mnt/build/ia16-private-isr-60d1-{normal,tail,negative}`.
These cover editable registers/FLAGS, stack switching and tail-chain behavior.
The documented 18-byte incoming-stack headroom precondition still applies.

The actual ChickenPXE migration is committed and pushed to
`blanham/ChickenPXE`, branch `work/c-private-isr-patty-free`, at
`92b28b2f6d916b39ae0a05713517ddd96714c905`. Its fresh O0/O2/Oz resident builds
and host floppy tests pass. The Oz resident is byte-identical to the tested
binary (SHA-256 `73e49914651f65a6341301d20a8c09c2362b9e97189d767867dd745032617ba2`).
Consumer builds use the pinned compiler bundle `/tmp/ia16-tools-35f7814`.

An actual 8088 runs the original boot diagnostic successfully. Direct CGA
backing-store capture shows `CHICKENPXE FLOPPY PASS`; a one-byte image-corruption
control shows `CHICKENPXE FLOPPY FAIL`. The loaded boot code matches the original
in both lanes. Retained archive:
`/mnt/build/issue30-consumer-8088-acceptance.tar.gz`, SHA-256
`b9a331c0ec8ed47d3be6c5d822a462cb8e129a9e6cba18cea9769b58b566c2ad`.

The earlier failure-loop interpretation was incorrect: success and failure
share the halt loop, and SI advances past the printed string's terminator.
The corrected screen and negative-control evidence establish the outcome.
This acceptance does not establish the hosted runtime contract in #37.

## Historical repair checkpoint (September 5)


The active continuation is `feature/ia16-dogfood-unblock-60`, based on:

```text
324d408065c8b15ad5e5ed2b26c6e6a2f10e443f  branch 59
```

Branch 59 contains the OMF-aware shared object-format switch work, following
branch 58 at `94cd18326cf77e4cf172c3656c33eea220b4cecd`. The branch-60 repair
addresses matrix/test invocation and ELF-format contracts, not backend release
certification. Resolve and record the final branch-60 SHA before validation.

The repair uses `clang -march=CPU` and preserves `llc/llvm-mc -mcpu=CPU`.
The matrix producer and verifier expect GNU-compatible `elf32-i386` output;
OMF still requires `omf-i86`. The two affected llc address-space tests use the
registered `-target-abi=MODEL` option instead of the unrecognized `-mabi`.
No CPU floor, memory model, negative instruction check, or matrix dimension
is removed. Test doubles reject incorrect option spellings instead of silently
accepting them. Passing those tests is only harness-level evidence.

## Recovered branch-57 result: build passed, suites failed

GitHub Actions run **33615454518** tested exactly:

```text
1ab52aabf83d1c2a98897e2d011c500070868adc
```

Its artifact, `ia16-branch57-focused-33615454518`, has SHA-256:

```text
66a4e304e60621d4ec682b7381b089f2c00409c0c49d4bf18ae47ca513d6243d
```

The assertions-enabled build completed all **4,161** build steps. Acceptance
tools were found, hashed, and versioned. Harness self-tests and the maximum
OMF communal regression passed. The segmented-memory property model reported
zero failures, including **1,000,000 randomized cases**, 147,456 exhaustive
cases, and 2,000,000 alias cases with seed 6678.

The subsequent lit suites did not pass:

| Suite | Discovered | Passed | Failed | Unsupported |
| --- | ---: | ---: | ---: | ---: |
| IA-16 CodeGen | 41 | 28 | 13 | 0 |
| IA-16 MC/object | 18 | 6 | 10 | 2 |
| IA-16 Clang | 25 | 9 | 16 | 0 |
| IA-16 linker/archive | 9 | 1 | 6 | 2 |

These are branch-57 observations, not results for later commits. In particular,
the recorded failures include all of the following distinct classes:

- Invocation/expectation problems: Clang `-mcpu`, llc `-mabi`, obsolete ELF
  naming, and REL checks expecting printed explicit addends.
- Input compatibility: `ld.lld -m elf_ia16` rejects the emitted EM_386 objects.
- Frontend semantics: explicit far-function address spaces are rejected by
  Sema; stack-address-space and MMX ABI expectations fail.
- Backend correctness: `far-ptr-big-struct.ll` hits a CodeGenPrepare assertion;
  `huge-pointers.ll` fails machine verification; pre-386 instruction and atomic
  gates require investigation. `186-instructions.ll` observes an immediate
  multi-bit shift on the 8086 path.
- Stale diagnostic/assembly expectations also exist. They must be separated
  from incorrect output with focused reproductions, not by weakening tests.

The result is **FAIL**, with four required suite gates failed. All eight
external hooks were skipped. There is no accepted 1,800-cell matrix, foreign
consumer matrix, or runtime verdict in this artifact.

## Runtime policy and release boundary

DOSBox-X, QEMU, and 86Box remain required runtime environments. 86Box is the
required full-system emulation gate and is an acceptable substitute for a
mandatory physical-PC smoke test. Record its version, machine configuration,
firmware and image hashes, exact compiler SHA, and deterministic result.
Physical hardware is optional; an absent run is non-blocking, but a configured
physical run that fails remains release-blocking.

The old `diagnostics/ia16-86box-runtime-67` skipped record is not a runtime pass.
Neither historical chat summaries nor branch names establish validation.

## Historical next-release work (September checkpoint)

Complete the invocation/format repair, reproduce the remaining frontend,
backend, MC, and linker failures on the resulting immutable checkpoint, and
close them without suppressing negative tests. Then rerun focused and broad
suites, the 1,800-cell schema-3 matrix, arithmetic execution, required foreign
consumers, and the three required emulators against one candidate. Keep `ia16`
and repository visibility unchanged until evidence supports integration.

See `IA16RepositoryCleanup.md` for post-acceptance cleanup. Preserve the failed
run's evidence before expiring or pruning its diagnostic refs and artifacts.
