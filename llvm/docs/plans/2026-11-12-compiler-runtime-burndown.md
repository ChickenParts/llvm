# Compiler/runtime defect integration plan

> For agentic workers: use independent implementation branches, followed by root review and combined acceptance. Preserve the original contributor branches.

**Goal:** complete the existing IA16 fixes and remaining compiler/runtime defects, including M68k native floating point, without restarting deferred platform bring-up.

**Architecture:** validate existing feature commits in a separate candidate before rebasing their changes into metachicken. Deploy tested code to the shared compiler incrementally through Ninja. Independent M68k and generic optimizer work remains isolated until its own acceptance succeeds.

## Existing IA16 candidates

- [x] Recover and inspect #222 (constant context transfer and raw entry), #303 (address-space-correct stack protection), and #197 (full-width BIOS interrupt calls).
- [x] Rebase copies of the #303 and #197 feature commits onto the #222 runtime acceptance checkpoint; do not rewrite contributor refs.
- [x] Validate the combined candidate using the maintained context-transfer, raw-entry, intcall32, and stack-protector guest runners; exercise all five memory models where the interface supports them.
- [x] Run the changed Clang/LLVM regression suites, legacy stackprotector bitcode upgrade, verifier/pass tests, and generic target controls.
- [ ] Review #221's recovered frontend/redeclaration/LTO stages and rerun its C/assembly and full/ThinLTO acceptance. Integrate only after its exact-register, DS/ES, CF, and stack-protector interactions pass.
- [ ] Push tested integration code, rebase the clean shared source, and use the maintained Ninja tool/runtime targets. Rerun original reproducers with the shared tools before closing issues.

## Independent compiler/runtime work

- [x] #304: repair far inline-assembly memory legalization and preserve SS/CS address spaces for near operands. Include inputs, outputs, ties, segment allocation constraints and distinct-segment runtime controls.
- [x] #209: verify driver/runtime selection, remove the remaining consumer link configuration gap, and run genuine Rooster M68k acceptance.
- [ ] #253: trace the earliest invalid access in the saved ARM32 evidence and obtain a causal reproducer before proposing an optimizer patch.
- [ ] #282: complete outstanding M68k large-PIC/older-CPU and shared/PIE dynamic-TLS acceptance. Preserve the already integrated static and carry/byte-swap fixes.
- [ ] #292: implement opt-in native M68k arithmetic, comparisons, conversions and a Linux hard-float ABI, with typed rounding, floating environment, compiler runtime, mlibc and headless runtime qualification. Preserve the existing NeXT ABI.
- [ ] Review the remaining original-runtime defects (#251/#252/#254), retaining archived originals and presenting any required exact source repairs for authorization before applying them.

## Verification and resource rules

Use Ninja targets and Ruby helpers; the existing llvm-lit runner is the specifically authorized Python exception. Reuse frozen, revision-matched libraries and generated headers for private candidates. Record source and input hashes, ordered archive membership (including duplicate filenames), commands and actual results. Avoid full duplicate LLVM builds. All guests run headless without program deadlines, with ownership and reaping recorded. Keep published handoffs and other sessions' processes untouched. A successful compile/link is not guest runtime acceptance.

## Recovery and acceptance checkpoint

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
