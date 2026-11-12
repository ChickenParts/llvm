# Compiler/runtime defect integration plan

> For agentic workers: use independent implementation branches, followed by root review and combined acceptance. Preserve the original contributor branches.

**Goal:** complete the existing IA16 fixes and remaining compiler/runtime defects, including M68k native floating point, without restarting deferred platform bring-up.

**Architecture:** validate existing feature commits in a separate candidate before rebasing their changes into metachicken. Deploy tested code to the shared compiler incrementally through Ninja. Independent M68k and generic optimizer work remains isolated until its own acceptance succeeds.

## Existing IA16 candidates

- [x] Recover and inspect #222 (constant context transfer and raw entry), #303 (address-space-correct stack protection), and #197 (full-width BIOS interrupt calls).
- [x] Rebase copies of the #303 and #197 feature commits onto the #222 runtime acceptance checkpoint; do not rewrite contributor refs.
- [ ] Validate the combined candidate using the maintained context-transfer, raw-entry, intcall32, and stack-protector guest runners; exercise all five memory models where the interface supports them.
- [ ] Run the changed Clang/LLVM regression suites, legacy stackprotector bitcode upgrade, verifier/pass tests, and generic target controls.
- [ ] Review #221's recovered frontend/redeclaration/LTO stages and rerun its C/assembly and full/ThinLTO acceptance. Integrate only after its exact-register, DS/ES, CF, and stack-protector interactions pass.
- [ ] Push tested integration code, rebase the clean shared source, and use the maintained Ninja tool/runtime targets. Rerun original reproducers with the shared tools before closing issues.

## Independent compiler/runtime work

- [ ] #304: repair far inline-assembly memory legalization and preserve SS/CS address spaces for near operands. Include inputs, outputs, ties, segment allocation constraints and distinct-segment runtime controls.
- [ ] #209: verify driver/runtime selection, remove the remaining consumer link configuration gap, and run genuine Rooster M68k acceptance.
- [ ] #253: trace the earliest invalid access in the saved ARM32 evidence and obtain a causal reproducer before proposing an optimizer patch.
- [ ] #282: complete outstanding M68k large-PIC/older-CPU and shared/PIE dynamic-TLS acceptance. Preserve the already integrated static and carry/byte-swap fixes.
- [ ] #292: implement opt-in native M68k arithmetic, comparisons, conversions and a Linux hard-float ABI, with typed rounding, floating environment, compiler runtime, mlibc and headless runtime qualification. Preserve the existing NeXT ABI.
- [ ] Review the remaining original-runtime defects (#251/#252/#254), retaining archived originals and presenting any required exact source repairs for authorization before applying them.

## Verification and resource rules

Use Ninja targets and Ruby helpers; the existing llvm-lit runner is the specifically authorized Python exception. Reuse frozen, revision-matched libraries and generated headers for private candidates. Record source and input hashes, ordered archive membership (including duplicate filenames), commands and actual results. Avoid full duplicate LLVM builds. All guests run headless without program deadlines, with ownership and reaping recorded. Keep published handoffs and other sessions' processes untouched. A successful compile/link is not guest runtime acceptance.
