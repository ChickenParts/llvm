# Compiler/runtime defect integration plan

> For agentic workers: use independent implementation branches, followed by root review and combined acceptance. Preserve the original contributor branches.

**Goal:** complete the existing IA16 fixes and remaining compiler/runtime defects, including M68k native floating point, without restarting deferred platform bring-up.

**Architecture:** validate existing feature commits in a separate candidate before rebasing their changes into metachicken. Deploy tested code to the shared compiler incrementally through Ninja. Independent M68k and generic optimizer work remains isolated until its own acceptance succeeds.

## Existing IA16 candidates

- [x] Recover and inspect #222 (constant context transfer and raw entry), #303 (address-space-correct stack protection), and #197 (full-width BIOS interrupt calls).
- [x] Rebase copies of the #303 and #197 feature commits onto the #222 runtime acceptance checkpoint; do not rewrite contributor refs.
- [x] Validate the combined candidate using the maintained context-transfer, raw-entry, intcall32, and stack-protector guest runners; exercise all five memory models where the interface supports them.
- [x] Run the changed Clang/LLVM regression suites, legacy stackprotector bitcode upgrade, verifier/pass tests, and generic target controls.
- [x] Review #221's recovered frontend/redeclaration/LTO stages and rerun its C/assembly and full/ThinLTO acceptance. Integrate only after its exact-register, DS/ES, CF, and stack-protector interactions pass.
- [x] Push tested IA16 integration code, rebase the clean shared source, and use the maintained Ninja tool/runtime targets. Rerun original reproducers with the shared tools before closing issues.

## Independent compiler/runtime work

- [x] #304: repair far inline-assembly memory legalization and preserve SS/CS address spaces for near operands. Include inputs, outputs, ties, segment allocation constraints and distinct-segment runtime controls.
- [x] #209: verify driver/runtime selection, remove the remaining consumer link configuration gap, and run genuine Rooster M68k acceptance.
- [ ] #253: trace the earliest invalid access in the saved ARM32 evidence and obtain a causal reproducer before proposing an optimizer patch.
- [ ] #282: complete outstanding M68k large-PIC/older-CPU and shared/PIE dynamic-TLS acceptance. Preserve the already integrated static and carry/byte-swap fixes.
- [ ] #292: implement opt-in native M68k arithmetic, comparisons, conversions and a Linux hard-float ABI, with typed rounding, floating environment, compiler runtime, mlibc and headless runtime qualification. Preserve the existing NeXT ABI.
- [ ] Review the remaining original-runtime defects (#251/#252/#254), retaining archived originals and presenting any required exact source repairs for authorization before applying them.

## Verification and resource rules

Use Ninja targets and Ruby helpers; the existing llvm-lit runner is the specifically authorized Python exception. Reuse frozen, revision-matched libraries and generated headers for private candidates. Record source and input hashes, ordered archive membership (including duplicate filenames), commands and actual results. Avoid full duplicate LLVM builds. All guests run headless without program deadlines, with ownership and reaping recorded. Keep published handoffs and other sessions' processes untouched. A successful compile/link is not guest runtime acceptance.

## Historical recovery checkpoint at 63ba409d2457

The WSL2 crash left some private object files and executables zero-filled or
empty. Source and archive manifests were verified before rebuilding affected
outputs; Ninja's no-work result alone was insufficient. Contributor branches
remain intact.

The shared compiler at `63ba409d2457` contains completed #197, #222, #303 and #304
fixes. Fresh acceptance passed 507 focused regressions, 427 additional M68k tests
and 30 inline-assembly guest cells across all five IA16 models, O0/O2, native,
full LTO and ThinLTO. Earlier acceptance also passed 45 guests and the original
512-byte boot-sector reproducer. Rooster's runtime-query/link fix passed its
maintained M68k NeXT guest acceptance and is integrated into Rooster metachicken.

For #221, independent review fixed a late-pragma near/far declaration conflict.
The rebased integration copy includes that repair and #304. Its private candidate
passed 104 RUN commands across 40 regression files, 30 inline-assembly guest cells
and 19 combined carry/stack-protector checks. The maintained auxiliary C/assembly/
LTO matrix remains the gate before integration and shared deployment.

The #282 far-branch candidate passed private instruction and runtime tests, but
review found an asynchronous-unwind gap in its temporary stack usage. Correct
unwind metadata is required before integration; the underlying CFI defects are
tracked by #308. The #292 native-FPU and matched runtime implementation remains
isolated pending complete ABI, rounding, floating-environment and packaging
qualification.

New intake: #306 requests bounded MZ maximum allocation for DOS parents that EXEC
children. #307 reports an intermittent IA16 SimplifyCFG crash; original source/
script hashes were verified, but 100 reported-compiler and 100 current-compiler
concurrent runs passed. A current-compiler Valgrind run found zero invalid-memory
errors. Both #307 and the separately unreproduced #253 remain open; neither has
a demonstrated causal fix.

## Current recovery checkpoint and native-FPU release gates

The shared compiler at `d0a389a51c9f` contains completed #197, #209, #221,
#222, #303, #304, #306, #308 and #309 fixes, plus the #310 multiplication
helper. Fresh post-recovery checks passed 557 focused and 587 M68k tests,
with unchanged tool hashes. Shared #221 acceptance passed 96 maintained
auxiliary C/assembly/LTO checks and 19 combined carry/stack-protector checks.
#306 passed genuine DOS nested-EXEC acceptance with an immutable staged handoff.

Independent review repaired the #282 asynchronous-unwind gap and harmless
inline-assembly rejection. Those fixes, #308's prologue/MOVEM/epilogue CFI,
and #309's aligned-frame preservation are integrated. Four shared-built
programs are byte-identical to guest-qualified programs after removing only
`.comment`; this is not a fresh guest run. Unchanged M68000/M68010 mlibc sources
compile, but complete old-CPU closure still needs the two OS atomic helpers in
#310. Their verified OS ABI is tracked by ChickenOS_dev#257; private per-DSO
locks are not a substitute.

The ordinary-operation #292 subset is isolated from the full strict-FP branch.
It preserves default soft float and the NeXT integer-return ABI, adds explicit
Linux hard float, rejects constrained operations it cannot implement, and
provides separate 68000/68010/68020 soft and 68040 hard runtime instances.

- [x] Build a coherent private compiler with frozen matching generic libraries,
  regenerated M68k tables and all consumers of changed target headers.
- [x] Pass 537 M68k CodeGen/MC tests, 16 M68k Clang driver tests, standalone
  source-built runtime tiers and matched hard/soft mlibc guest acceptance.
- [x] Independently repair link-only CPU-floor bypasses with libgcc,
  `-nostdlib`, `-nodefaultlibs` and `-r`; validate the driver/query matrix.
- [x] Integrate the separately tested binary64 mul/div precision repair.
  The original helper returned minimum normal for maximum binary64 subnormal
  multiplied by 1.0 under single-precision FPCR. Qualify the staged-source
  runtime under all three precision settings and four rounding modes, retaining
  the original red result and avoiding precision-sensitive result reloads.
- [x] Review and validate the exact combined branch, then rebase it into
  `metachicken` and push. Do not import unqualified strict-FP drafts.
- [x] Configure the shared runtime graph using the recorded CMake executable
  and source/build spellings; all fourteen previous instances remain and the
  graph now contains eighteen. Executable deployment and guest checks remain
  separate gates below.
- [ ] Coordinate shared readers, update its clean source by rebase, and build
  incrementally with Ninja. Reapply `M68kLinuxBuiltins.cmake` using the recorded
  CMake source/build spellings documented in `SharedBuild.md`.
- [ ] Build the actual aggregate `builtins` graph with all eighteen instances;
  verify the previous fourteen remain and query each CPU/ABI runtime archive.
  Rerun changed driver/target suites and combined runtime fixtures with shared
  tools before announcing deployment.

Two private consumer compiles crashed on their first attempt and passed retry.
Thirty-six exact replay runs and four Valgrind invalid-access runs found no
reproduction or invalid access; frozen inputs stayed unchanged. These results
do not establish a causal fix or justify attributing the failures to hardware.

#292 remains open beyond the staged release. Full strict dataflow, exception
semantics, frontend support, enabled traps and physical CPU/FPSP acceptance
must be qualified separately; QEMU arithmetic success does not establish them.
