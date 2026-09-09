# Non-extension issue repair plan

**Goal:** Fix and verify open correctness/acceptance issues #26, #27, and #28 on metachicken. User excludes platform/API extensions (#11–15 and #29–30).

**Approach:** Reproduce existing failures on the combined compiler, repair root causes in independent Clang, X86 CodeGen, MC/LLD domains, then build and validate one immutable candidate. Preserve CPU-floor negatives and all acceptance matrix dimensions. Existing contributor worktrees/builds remain intact. No PRs.

- [x] Inspect clean branch, issue scope, and instructions.
- [x] Reproduce IA16 CodeGen failures with `llvm-lit -sv llvm/test/CodeGen/X86/ia16` and retain JSON.
- [x] Repair frontend/MMX/driver failures from `metachicken-clang-ia16-final.json`; reproduce each before changes and check emitted ABI/bytes before updating stale text.
- [ ] Repair X86 lowering/atomic/CPU-floor failures and the Clang-triggered backend crashes; preserve negative instruction guarantees.
- [x] Repair MC/object/linker failures and intended feature discovery; retain exact encoding/addend checks.
- [x] Verify #27 using full `llvm/test/CodeGen/M68k` and `llvm/test/MC/M68k`, including pipeline.ll.
- [ ] Verify #28 OMF addends and consumer acceptance on a separate immutable build.
- [ ] Audit and execute #26 schema-3 matrix, arithmetic, required external consumers, DOSBox-X, QEMU and 86Box acceptance using repository runners.
- [ ] Rebuild all affected tools once source changes stabilize; rerun focused and relevant adjacent suites.
- [ ] Commit/push verified repairs, update original local checkout, and record issue-specific evidence. Close only issues whose complete acceptance criteria pass; report concrete external blockers without claiming acceptance.

Source workspace: `/mnt/build/llvm-unified-20260909`.
Build workspace: `/mnt/build/metachicken-build`.
Starting published revision: `82c1baccecb9`.

## Development verification (not release acceptance)

- Original Clang IA16 selection: 35/35 pass after the driver, calling-convention, MMX and static-relocation test repairs.
- Expanded backend selection after the third build: 70/70 pass, including sret, complete byval stack slots, stack index materialization, inline-assembly address constraints, atomic diagnostics and far relocations.
- Owned MC/OMF/image/LLD/far-pointer selection: 32/32 pass.
- M68k CodeGen/MC: 179/179 pass; additional pipeline dependencies are required by CodeGenPrepare, and strict pipeline ordering checks remain enabled.
- IA16 harness unit tests: 46 pass after explicit IA16 disassembly selection. The emitted ELF machine ID remains EM_386; decoding it as ordinary i386 produces false 32-bit register findings.
- Executed QEMU arithmetic probe: tiny/small × O0/O2, each with 2,806 arithmetic checks and three ABI checks. All four positive runs pass and all four wrong-expectation controls fail at the intended check. This exploratory run records dirty source and is not the immutable release verdict.
- Historical Actions artifact 9845861766 retained locally; SHA256 matches 66a4e304e60621d4ec682b7381b089f2c00409c0c49d4bf18ae47ca513d6243d.

Independent review identified over-aligned/empty variadic aggregate slot inconsistencies. The pending final build includes word-aligned byval arguments with local realignment, minimum two-byte empty aggregate slots, and indirect C++ vararg pointer slots. The same build includes OMF llvm-nm support, packed floating-point far-memory transfers and near dynamic stack allocation in compact/large models. All changes require fresh executable verification before publication.

The full 1,800-cell matrix remains mandatory. Earlier diagnostic runs exposed real failures and have not established acceptance. Required foreign-tool paths (JWlink, Microsoft MASM/LINK, GNU IA16 binutils) were requested from the owner. Available emulator/consumer fixtures are isolated under `/mnt/build/metachicken-consumer-acceptance`; no active consumer build was replaced.

## Additional GitHub audit and regression gates

The fresh GitHub audit found no additional non-extension issues. PRs #16 and
#23 were closed because their heads are ancestors of published metachicken.
PR #17 was closed using exact equality of its three implementation blobs with
integrated branch-49 content; its head itself is not an ancestor. PR #25's
three missing self-hosted validation files are being adapted for integration.

After the fifth build, the focused backend/OMF selection passes 73/73. The
48-cell diagnostic matrix passes 40/48, with remaining failures isolated to
unsigned word-to-FP conversion in compact/large models with x87. The generic
expansion introduces a far constant-pool address after type legalization. A
native x87 stack-memory conversion is under executable validation, including
strict FP and compact/large regressions. This is not a full matrix verdict.

The broad X86 CodeGen run discovers 5,719 tests: 5,512 pass, 15 expected failures,
and 192 failures. Five failures were the now-repaired near-stack/far-pointer
classification regression; three require missing llvm-profdata. The remaining
crashes and output mismatches require differential baseline analysis and are
not claimed to be pre-existing merely because IA16 tests pass.

GNU IA16 binutils were found under /usr/local/bin. Exact-candidate GNU IA16 and
WLINK interoperability hooks are being prepared; JWlink and Microsoft MASM/LINK
remain separate acceptance requirements.

## Matrix and runtime repair verification

The eighth development tool snapshot passes all 1,800 schema-3 cells, with
objects retained and every CPU-floor audit enabled. Evidence is in
`/mnt/build/issue26-schema3-matrix-after8`; this is a dirty-source development
run and must be repeated on the immutable successor before release acceptance.
The focused backend selection passes 73/73, including strict FP, unsigned word
conversions and far-model constant materialization. Clang IA16 plus adjacent
varargs tests pass 48/48 after binding the indirect-varargs check to the actual
`ap` cursor load rather than the earlier `va_start` temporary load.

Independent review found no issues in the new IA16 x87 lowering; ordinary
32/64-bit FP conversion and no-x87 probes also pass. The QEMU x87 oracle passes
eight lanes (tiny/small × O0/O2 × positive/intentional-negative), checking exact
IEEE representations and unsigned fractional truncation. The positive guest
returns zero and exits 33; the altered-expectation control fails at check 101
and exits 65. Evidence: `/mnt/build/x87-exploratory-next8b-82c1bac`.

Real GNU IA16, candidate LLD (ELF and OMF), WLINK and separately built JWlink
interoperability lanes pass with byte-identical outputs. These are development
runs; the immutable consumer and interoperability reruns remain outstanding.

PR #25 is merged and published as `b8cd87f24e1f`; the original local metachicken
checkout was fast-forwarded to that CI-only merge. Compiler fixes remain
separate pending work. The assembler padding crashes were traced to an invalid
cast of a composition wrapper to the original encoder; the wrapper now derives
from the encoder so the existing prefix helper can forward correctly. That
repair and ordinary-code16 CPU-floor scoping are in executable validation.

The ninth complete tool build passes the M68k CodeGen/MC suites (179/179).
The published CI selection discovers 164 tests: 163 initially pass; the last
Driver/fobject-format-omf.c failure expected the retired private ELF label.
The emitted header is EM_386, matching GNU IA16 and the ELF writer policy;
correcting that label passes the focused test without changing emission.

Three ordinary X86 crashes reproduce on this build. Penryn and C86 M4–M8
feature lists omitted the 386 baseline while enabling x86-64; FeatureX86_64
now implies Feature386. Legacy i386-code16 retains 32-bit pointers and ABI,
so its i32 register class must remain available: only native IA16 splits i32.
Both root-cause repairs await rebuilt red/green verification.

The ordinary legacy-code16 regression was expanded to include verified i32
select/overflow and a stack-argument identity return. This exposed further
native-ABI leakage after the initial crash repair: custom operation actions,
return splitting, calling-convention delegation, GR32 rejection and pointer
register hardware modes must distinguish native IA16 from i386-code16.
Native-only lowering guards now use isIA16; upstream's original code16
displacement behavior and 32/16-mode assertion remain intact. Rebuild and
stronger red/green verification are in progress.

MC/X86 build9 passes 666/667; all eight encoder-wrapper padding/relaxation
crashes and the ordinary-code16 CPU-floor rejection are repaired. The remaining
Darwin CFI register-name mismatch shares duplicated DWARF alias names with
many broad CodeGen failures; source-level correction is under review.

Real MASM 6.15 input was assembled under Wine and linked by candidate LLD and
WLINK to byte-identical output. A Microsoft 16-bit LINK executable remains
unavailable; the discovered VC98 LINK is Win32 and is not substituted.

The owner clarified that more issues should be included. The working scope
now includes compiler entry/callback issues #29 and #30 while excluding the
platform expansion projects #11–15. Their typed-context/entry design is being
prepared separately so the existing acceptance candidate can be frozen.

The sixteenth development llc snapshot passes all 72 focused IA16 backend
tests and seven ordinary-target regressions, including cmp16/pr32610/x86-16,
the new verified code16 i32/select/overflow/local-address/return checks,
fold-add-16, atomic-mi and avx512-intrinsics. Code16 now retains ordinary
32-bit arguments, pointers and near returns. IA16 CPU-floor checks remain
active. The CFI mapping correction restores canonical i386 reverse aliases
without changing the generated forward DWARF numbers or IA16 mappings.
Broad CodeGen and MC reruns are pending on this stable snapshot.

Stable16 broad results: MC/X86 668/668 pass. CodeGen/X86 discovers 5,721:
5,644 pass, 15 expected failures, 62 FileCheck failures. There are no compiler
crashes or missing-tool failures. All 62 names were already failing in the
earlier 188-failure run; 126 previously failing tests now pass. These residual
output differences remain under source-level investigation and are not declared
harmless or resolved. Evidence: /mnt/build/luna-broad-x86-after16.{json,log}.

A GeneratePressureSet exclusion experiment changed only generated pressure
set names/comments, not numerical pressure data, and was removed. The verified
repairs are being committed as a candidate for immutable consumer testing;
issue #26 remains open pending its full acceptance boundary and residuals.
