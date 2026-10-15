# #180: explicit retention of static firmware functions

The minimal reproduction shows that `-femit-all-decls` emits both an unused
assembly-label carrier and its assembly-only static helper in frontend IR,
but the O1 pipeline deletes both. The final object leaves the handler undefined.
The original POT.c has this exact shape. Retaining only the carrier is
insufficient: helpers reached solely through assembly must also survive.

Recommended implementation: a default-off native `-fkeep-static-functions`
option, following the existing `-fkeep-inline-functions` pattern. Force emission
of eligible defined free functions with internal linkage and register them with
the existing LLVM used/compiler-used mechanism to prevent compiler deletion.
Keep normal optimization inside their bodies. Restrict the first version to C
and Objective-C and reject C++/Objective-C++ explicitly. Cover inherited internal
linkage and static-inline definitions, without emitting mere declarations.
Keep ordinary defaults and -femit-all-decls semantics unchanged. No assembly
string parsing or recognition of NeXT-specific symbol names.

Alternatives: automatic retention based on basic-assembly syntax is narrower but
misses assembly-only helper dependencies and requires brittle assembly analysis.
Disabling all LLVM optimization retains code but leaves the current ROM too large.
Source attributes or wrapper calls are excluded by the unchanged-source rule.

Qualification: driver forwarding and last-flag-wins; default/negative controls;
O0/O1/O2 IR and M68k object retention of carrier, labels, and helper; non-static,
prototype-only, static-inline, prior-static-declaration, and rejected C++ modes;
existing retention regressions. Then compile the original firmware at O1 with
this opt-in flag, verify source identity and image/ROM capacity gates. Only after
private validation and review: commit, push immediately, rebase metachicken,
update the shared compiler with incremental Ninja, and repeat acceptance.

This option preserves object emission; it does not supply missing source
arguments, repair arbitrary calling-convention errors, promise linker retention
under every garbage-collection mode, change ROM capacity, or prove guest boot.
No archived C, header, or assembly source edits are authorized. The sole source
exception remains generated firmware version strings with the Git revision.

Evidence: build.ninja, probe.c, frontend.ll, optimized.ll, optimized.nm in this
directory; existing original firmware receipts under
/mnt/build/llvm/next-firmware-knr-audit-20261015/.

## Implementation and acceptance plan (approved 2026-10-15)

1. Add failing Driver/CodeGen tests for the flag, language guard, effective
   internal linkage, static inline, prototype-only controls, optimized IR and
   M68k object symbols. Record baseline failures before production changes.
2. Add CodeGenOptions.def/Options.td marshalling, driver forwarding and a
   C/Objective-C language guard. Follow KeepInlineFunctions in CodeGenModule
   emission and used-global registration; keep defaults unchanged.
3. Root owns incremental private Ninja builds. Run focused tests, existing
   keep-inline/static-const/persistent-storage tests, and the existing 675-test
   NeXT compiler/MC/linker batch plus new coverage. Obtain independent review.
4. Qualify original firmware at O1 with the explicit retention option. Run
   maintained helper and source-identity targets, link boot/diagnostics/ROM,
   and record the unchanged capacity gate. No source changes or guest claims.
5. Commit and push each change immediately, integrate by rebase, update the
   shared toolchain incrementally, repeat relevant acceptance, and publish
   exact receipts and remaining gates in #180/#82/#98 and build documentation.

## Qualified result

Implementation `8baeb1833268` is integrated on metachicken and the shared
compiler is updated incrementally. Private regressions pass 669 tests with
17 unavailable AArch64 tests; shared regressions pass all 686 tests. Independent
specification and code-quality reviews found no blockers. All 60 firmware
input identity checks and helper tests pass. At O1 without inlining, the
original ROM allocates 104336 bytes and packages within the unchanged
131072-byte gate. Standalone boot and diagnostics also pass image checks.
No original source edits or guest execution are claimed. Full evidence:
`/mnt/build/llvm/next180-static-retention-20261015/shared-receipt.json`.
