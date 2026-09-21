# Metachicken integration plan

Goal: consolidate maintained fork work, merge current upstream main, and publish
metachicken as the local and GitHub default branch, as requested by Bryce.

Use merge commits to preserve contributor history. Start from
7f3255234427 (integration/chickendos-ia16-m68k), which already contains fork main,
ia16, integration/chickenos-m68k, and ChickenPXE repairs. Preserve other worktrees.

- [x] Inspect branches, recent commits, root instructions, and coordination issues.
- [x] Audit remaining feature tips for substantive changes; record superseded branches.
- [x] Merge OMF addends, Macintosh bootstrap, platform plans, Objective-C spelling,
      and outstanding IA16 fixes; resolve conflicts by inspecting both changes.
- [x] Fetch and merge upstream main; retain target functionality across API changes.
- [x] Build affected compiler/linker targets and run focused regression suites.
- [x] Independently review integration, record exact tests and remaining limitations.
- [x] Push metachicken and update the original local checkout/tracking.
- [ ] Set GitHub default branch: blocked by the local GitHub policy wrapper;
      account-owner terminal confirmation is required.

No release-acceptance claim is implied by consolidation. Issue #26 requires broader
IA16 execution and external-consumer evidence than compiler regression tests.

## Integrated inputs

- Fork main: c5ed17f3cc7e, already in the starting integration.
- ChickenDOS/ChickenPXE/M68k integration: 7f3255234427.
- External OMF addends: 5377da290da3.
- Teratoma Objective-C spelling: 5e5e0f2a367e.
- Macintosh bootstrap: 336756bb66bc; platform plans: 699f52f10ccb.
- IA16 post-build repairs through branch 61: 89228dbc9336.
- Upstream main: e4833173af64 (September 9, 2026), merge f4dc50395129.
- SSO correctness d8515d15d2ac and final audit fe734dcb920f, reconciled and
  materialized at 1d8b415a8592 before combining with upstream.

Earlier SSO final-validation and correctness reconciliation commits have identical
full trees. Historical export, probe, automation and diagnostics branches are
coordination artifacts rather than additional maintained implementations. Older
IA16 overlap/MMX/release-evidence branches have later equivalents in integration.

## Validation results

- Macintosh Python tooling: 260 tests pass with Python 3.11; generated API and module checks pass.
- IA16 harness unit tests: 46 tests pass (includes expected rejection fixtures).
- Assertions build passes: X86, ARM, PowerPC, experimental M68k; Clang, LLD,
  selected LLVM tools, and `mac68k-toolchain` runtime objects.
- M68k MC/CodeGen plus segment tests: 181 pass. Clang M68k: 24 pass.
- Mac tooling lit: 20 pass, including C/C++ header compilation and runtime packaging.
- Clang IA16/Teratoma: 21 pass, 14 baseline failures.
- LLVM IA16: 67 pass, 19 baseline failures, 4 unsupported.
- Focused LLD IA16/M68k: 17 pass, 1 baseline failure.
- SSO: all 48 tests pass, including native O0/O2 byte/value oracles and atomic
  updates at O0/O3. Adjacent native Clang bitfield/atomic/pointer tests: 29 pass,
  2 unsupported. LLVM enum debug tests: 7 pass.

## IA16 residual regression-test inventory

The first combined-tree lit results are retained locally in
`/mnt/build/metachicken-{clang,llvm,lld}-lit.json`. They contain 36 IA16 failures:
15 Clang, 19 LLVM, and 2 LLD. Two integration regressions are fixed and pass after
rebuild/rerun: IA16 driver linker emulation and parallel OMF garbage collection.
They are excluded from the residual inventory below. The remaining
34 comprise 31 tests named in the published baseline inventory and three
additional failures reproduced with older tools. This is triage evidence, not
release acceptance or a claim that every baseline failure has the same root cause.

### Tests already listed in issue #26

[Issue #26](https://github.com/ChickenParts/llvm/issues/26) records candidate
`1ab52aabf83d1c2a98897e2d011c500070868adc`, Actions run `33615454518`, and artifact
`ia16-branch57-focused-33615454518` (ID `9845861766`, SHA-256
`66a4e304e60621d4ec682b7381b089f2c00409c0c49d4bf18ae47ca513d6243d`). All 31 exact
paths below appear in its failed inventory. The current failures include stale
invocations and printed-output expectations, MMX ABI/feature constraints,
segmented-address lowering, and missing negative atomic diagnostics. No
illegal-instruction or negative CPU-floor check was relaxed during integration.

**Clang (12):**

- `CodeGen/X86/ia16-mmintrin.c`
- `CodeGen/X86/ia16-mmx-call-abi.c`
- `CodeGen/X86/ia16-mmx-emms.c`
- `CodeGen/X86/ia16-mmx-register-allocation.c`
- `CodeGen/X86/ia16-mmx-target-attribute.c`
- `CodeGen/X86/ia16-pentium-mmx.c`
- `CodeGen/X86/ia16-stack-address-space.c`
- `CodeGen/X86/ia16-system-intrin.c`
- `CodeGen/X86/ia16-target-abi.c`
- `CodeGen/X86/ia16-x86intrin-mmx.c`
- `Driver/ia16-cpu-state.c`
- `Driver/ia16-datalayout-backend.c`

**LLVM (18):**

- `CodeGen/X86/ia16/8086-compat.ll`
- `CodeGen/X86/ia16/atomic-cpu-floor.ll`
- `CodeGen/X86/ia16/far-pointers.ll`
- `CodeGen/X86/ia16/omf-dso-local.ll`
- `CodeGen/X86/ia16/pentium-mmx.ll`
- `CodeGen/X86/ia16/segmented-atomics-unsupported.ll`
- `CodeGen/X86/ia16/zext-load-i8-i16.ll`
- `CodeGen/X86/ia16/zext-rr-mcp-eliminates-byte-copy.ll`
- `MC/X86/ia16-cpu-ceiling.s`
- `MC/X86/ia16-cpu-floor-186.s`
- `MC/X86/ia16-cpu-floor-286.s`
- `MC/X86/ia16-cpu-floor-486.s`
- `MC/X86/ia16-cpu-floor-matrix.s`
- `MC/X86/ia16-cpu-floor-pentium.s`
- `MC/X86/ia16-elf-reloc-widths.s`
- `MC/X86/ia16-elf-segelf-aux.s`
- `MC/X86/ia16-elf-segelf-local-section.s`
- `MC/X86/ia16-relocs.s`

**LLD (1):**

- `ELF/ia16-basic.s`

### Additional failures reproduced with baseline tools

The tools under `/mnt/build/llvm-omf-external-addends-build/bin` report Clang
`23.0.0git`, commit `7f32552344279fd845d0d4ecae1d4a985e0441fd`, assertions enabled.
The following commands ran against the current test inputs from the repository
root, using that directory's `clang` or `llc` rather than the combined-tree tools:

| Test | Baseline reproduction | Observed result |
|---|---|---|
| `clang/test/AST/ia16-watcall-print.cpp` | `clang -cc1 -triple ia16-none-elf -target-cpu 8086 -std=c++17 -ast-print clang/test/AST/ia16-watcall-print.cpp` | Prints `__attribute__((watcall))` twice; current test expects once. |
| `clang/test/Frontend/ia16-omf-embed-bitcode.c` | `clang -cc1 -triple ia16-pc-msdos-omf -emit-obj -fembed-bitcode=all clang/test/Frontend/ia16-omf-embed-bitcode.c -o /tmp/metachicken-old-embed.obj` | Backend fails with `Cannot emit physreg copy instruction`, also seen on the combined tree. |
| `llvm/test/CodeGen/X86/ia16/no-scaled-index.ll` | `llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 llvm/test/CodeGen/X86/ia16/no-scaled-index.ll -o /tmp/metachicken-baseline-noscale.s` | Both compilers emit `movb $2, %cl` followed by `shlw %cl`; the stale test expects immediate `shlw $2`, which is unavailable on 8086. The check was not changed to permit illegal instructions. |

Baseline Clang also reproduces rejection of `-mmmx` in the already-listed
`ia16-pentium-mmx.c` test. These baseline reproductions and the issue inventory
bound this consolidation work; resolving the broader release-acceptance failures
remains issue #26 work.

## Reproduction and review

Validated implementation commit: `d3528616e71e`. Local logs and lit JSON are
retained under `/mnt/build/metachicken-*`. The build is
`/mnt/build/metachicken-build`, configured with:

```sh
cmake -G Ninja -S llvm -B /mnt/build/metachicken-build \
  -DCMAKE_BUILD_TYPE=Release -DLLVM_ENABLE_ASSERTIONS=ON \
  '-DLLVM_ENABLE_PROJECTS=clang;lld' \
  '-DLLVM_TARGETS_TO_BUILD=X86;ARM;PowerPC' \
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD=M68k \
  -DLLVM_PARALLEL_LINK_JOBS=2 -DLLVM_INCLUDE_BENCHMARKS=OFF
```

The built targets include Clang, LLD, llc, llvm-mc, object inspection tools,
FileCheck, split-file, not, llvm-dwarfdump, LTO tools, and mac68k-toolchain.
Focused lit discovery used `(scalar[-_]storage[-_]order|fsso-struct)` in the
Clang test site; `(?i)(ia16|teratoma)` and `(?i)m68k` in Clang;
`(?i)ia16` in LLVM; and `(?i)(ia16|m68k)` in LLD. Entire M68k MC/CodeGen
and llvm-mac68k-pack tool directories were also exercised. Python tooling was
run with `python3.11 -m unittest discover -s llvm/utils/mac68k/tests` and
the built LLVM tools on PATH. The SSO runner's build requirements were enforced
in this superset build without reconfiguring away LLD/M68k.

Independent reviews covered branch ancestry/superseded tips, upstream API
adaptations, M68k ABI and assembler encodings, OMF GC, and SSO storage and
atomic lowering. Review findings were reproduced with real tools and repaired.
All selected maintained input tips and the recorded upstream main commit are
ancestors of the integration. Existing contributor branches and worktrees are
preserved. No pull request was opened.

The full LLVM suite, IA16 1,800-cell matrix, external consumers and emulator
acceptance were not run. The 34 baseline IA16 failures above remain visible;
this consolidation does not close issue #26 or certify a release.

## Publication

`metachicken` was pushed successfully, and the original checkout is on it,
tracking `github/metachicken`, with a clean working tree. Its local remote HEAD
also points to metachicken. GitHub still reports `main` as the default branch.

The local `/home/blanham/.local/bin/gh` policy wrapper blocked
`gh repo edit ChickenParts/llvm --default-branch metachicken`, reporting that
approval requires the account owner to run the command in their own terminal.
The wrapper was not bypassed. That command is the only remaining publication
step; all branch integration and push work is complete.

Follow-up verification on September 9: `gh repo view ChickenParts/llvm
--json defaultBranchRef` now reports `metachicken`. The account-owner step has
been completed. Subsequent correctness and acceptance work is tracked in
`2026-09-09-nonextension-issues.md`.
