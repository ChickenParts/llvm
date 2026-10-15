# NeXTSTEP pointer-volatility implementation plan

> For agentic workers: use subagent-driven-development and test-first work,
> followed by independent specification and quality reviews.

Goal: implement the design approved by Bryce on 2026-10-15 in
`NeXTSTEPVolatilePointerDesign.md`, then qualify original firmware privately and
in the canonical shared compiler.

Architecture: a benign default-off C/Objective-C CodeGen option marks lvalues
from source pointer-derived designators volatile. Carry that qualifier through
subobjects and aggregate operations without changing AST types, declarations,
ABI or pointer conversion rules. Existing volatile lowering implements the
actual accesses; builtin/library/runtime calls retain their own contracts.

Tech stack: Clang C++, LLVM IR/FileCheck/llvm-lit, incremental Ninja, existing
Ruby CMake/Ninja firmware qualification and pinned-QEMU/QMP guest helpers.

## 1. Regression tests before implementation

Files: new `clang/test/Driver/gnu-volatile-pointer-accesses.c`,
`clang/test/CodeGen/gnu-volatile-pointer-accesses.c`, and
`clang/test/CodeGenObjC/gnu-volatile-pointer-accesses.m`.

- [x] Add a motivating masked read and repeated/sequenced access tests:

```c
unsigned enabled(unsigned *p) { return !!(*p & 0x01000000); }
unsigned twice(unsigned *p) { unsigned a = *p; return a + *p; }
void writes(unsigned *p) { *p = 1; *p = 2; }
```

  At O1, mode IR requires volatile i32 reads/writes; M68k assembly requires
  longword read for `enabled`, while default behavior may narrow it to a byte.
- [x] Cover `p[i]`, `i[p]`, `p->s.f`, pointer-derived array members, complex and
  vector elements, bitfields, discarded scalar/aggregate reads, aggregate copies
  in both directions and call-return destinations. Direct local/global/array/VLA
  accesses stay ordinary. Address-only `&p->field` does not read that field.
- [x] Cover atomics (volatile atomic, original ordering), explicit builtin calls
  (unchanged contracts), ObjC ivars (qualified) vs runtime/property calls, and
  diagnostic behavior for unsupported collectable GC aggregate copies.
- [x] Driver positive/negative/last-flag-wins, C/ObjC forwarding, cc1 negation,
  C++/ObjC++ and OpenCL guards. Keep source type-identity controls unchanged.
- [x] Run maintained private llvm-lit before implementation; enabled cases must
  fail because `-fgnu-volatile-pointer-accesses` is unknown. Save the log under
  `/mnt/build/llvm/next119-volatile-pointers-20261015/`. Existing Python-based
  llvm-lit is authorized; do not write custom Python.

## 2. Option and source-designator lowering

Files: `clang/include/clang/Basic/CodeGenOptions.def`,
`clang/include/clang/Options/Options.td`,
`clang/lib/Driver/ToolChains/Clang.cpp`,
`clang/lib/Frontend/CompilerInvocation.cpp`,
`clang/lib/CodeGen/CGExpr.cpp`, supporting `CodeGenFunction.h` if needed.

- [x] Add the same benign/default-off plumbing as GNURegisterAsmOutputs:

```c++
CODEGENOPT(GNUVolatilePointerAccesses, 1, 0, Benign)
```

  Use positive/negative driver and cc1 BoolFOption forms; reject unsupported
  languages when enabled, without changing behavior when disabled.
- [x] Use a bounded source-designator policy covering dereference, pointer
  subscript, arrow, recursively derived dot/array/vector components and explicit
  ObjC ivars. Reuse `LV.getQuals().addVolatile()`/existing qualifier APIs instead
  of rewriting source or AST types. Inspect the actual array decay operand so
  direct arrays including VLAs remain ordinary.
- [x] Ensure direct `EmitArraySubscriptExpr` callers cannot bypass the policy.
  Preserve bitfield/nested subobject volatility through existing field lowering.
  Do not mark compiler-generated temporary accesses or all pointer-variable
  reads volatile merely because they contain an address.

## 3. Aggregate and discarded-value paths

Files: `clang/lib/CodeGen/CGExprAgg.cpp`, relevant existing CodeGen helpers and
focused tests from step 1. Use existing volatile-aggregate behavior as the base.

- [x] Force materialization for discarded pointer-derived aggregate reads even
  though AST types remain unqualified; preserve volatile copy flags.
- [x] For aggregate call results targeting such destinations, materialize a
  temporary then perform a volatile destination copy when direct sret would
  bypass volatile lowering. Keep function ABI and ordinary direct destinations.
- [x] Diagnose unsupported collectable GC aggregate paths if their runtime copy
  cannot preserve the mode's contract. Do not silently discard the qualifier.
- [x] Document exact contract, limitations and cost in `clang/docs/UsersManual.md`.
  No new CPU fences, arbitrary MMIO width promises for aggregates/bitfields,
  reinterpretation of explicit builtins, or C++ behavior is authorized.

## 4. Private compiler and original firmware validation

- [x] Root builds with `ninja -C /mnt/build/llvm/ce-arm-validation-20261011 -j8 clang`,
  then runs focused maintained llvm-lit tests. Resolve failures before claiming
  success. Repeat Ninja for edits saved during a running dependency snapshot.
- [x] Root extends the existing #181 regression runner with these tests and
  meaningful neighboring volatile/aggregate/atomic tests. Run the suites once
  final edits pass; preserve exact counts and unavailable target tests.
- [x] Obtain independent spec review, then quality review; fix and retest issues.
- [x] Adapt #181 Ruby/Ninja firmware qualifier into the new evidence directory,
  adding only the approved flag to O1/no-inline/native compatibility flags.
  Run source identity, helpers, boot, diagnostics, release040 and rom-package.
  Require original 60 input identities and unchanged size/reset/CRC gates.
- [x] Inspect the generated SCC CSR longword access. Fresh disposable candidate
  and stock guests use pinned QEMU, both RTC profiles, raw mon.bin, no deadlines,
  patches or source edits. Record whether #119 is passed separately from POST
  and disk boot; track later genuine failures without inventing acceptance.

## 5. Commit, integrate, shared qualification

- [x] Root commits reviewed/tested work and immediately pushes the feature branch.
  Rebase onto freshly fetched github/metachicken, integrate by rebase, and push
  canonical metachicken. No merge/PR/force-push or unrelated branch changes.
- [x] Root advances `/mnt/build/llvm/metachicken-source` only to tested code and
  incrementally rebuilds shared Ninja tools. Repeat shared compiler tests and
  original firmware gates, then compare fresh guest results.
- [x] Freeze new receipts and immutable handoff; preserve #180/#181 bundles.
  Update checked-in design/plan/runtime docs and #119/#82/#98 with actual results.
  Push every resulting commit immediately. Preserve the user's checkout branch.

## Verified result (2026-10-15)

Implementation `cea88abe2584` is reviewed, integrated and pushed to metachicken,
and built in the canonical shared toolchain. Private tests: 694 pass, 17
unavailable; shared: 711 pass. Original firmware: 60 input identities and
52 helper tests / 243 assertions pass, as do unchanged image/CRC/capacity gates.
ROM allocation: 106064 of 131072 bytes. Both fresh shared guests boot the
original disk and execute the shell marker. MC68HC68T1 full POST passes;
MCS1850 RTC error 91 remains #125. #119's SCC width/access contract is accepted.
See `NeXTSTEPVolatilePointerAcceptance.md`; old bundles are preserved and the
new frozen bundle is `qualified-cea88abe2584/` in the #119 evidence directory.
