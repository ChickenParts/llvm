# Legacy Objective-C qualification implementation plan

> Execute with subagent-driven-development and independent spec/quality reviews.

**Goal:** Implement the user-approved default-off contract in
`2026-11-01-next280-legacy-objc-design.md`, preserving archived sources.

**Architecture:** Use ordinary frontend language-option plumbing and narrowly
gated Sema behavior. Preserve existing target ABI and genuine ivar layout.
No source adapters, header injection, warning suppression or runtime shims.

**Tech stack:** Clang C++, lit/FileCheck, Ruby, CMake/Ninja, M68k NeXT.

## Task 1: Controls and driver forwarding

- [ ] Add reduced tests under `clang/test/SemaObjC`, `clang/test/CodeGenObjC`
  and `clang/test/Driver` for the approved contract. Establish current failures
  and preserve defaults as negative controls before implementation.
- [ ] Independently check the archived compiler semantics cited by the design;
  request root's headless guest slot if executing the archived frontend is needed.
- [ ] Repair #283 separately: consume both existing related-result inference
  driver options, retain last-option-wins behavior and rewriter defaults, and
  test the actual semantic difference. No new language mode is needed for #283.
- [ ] Commit and push the reviewed preparatory driver fix with test results.

## Task 2: Explicit mode and self/ivar behavior

- [ ] Add default-off plumbing in `clang/include/clang/Options/Options.td` and
  `clang/include/clang/Basic/LangOptions.def`, with frontend serialization and
  driver forwarding following existing patterns. Reject C++, ARC and non-ObjC
  mode use rather than weakening those language modes.
- [ ] In `clang/lib/Sema/SemaObjC.cpp` and the relevant expression/lookup paths,
  give class-method self object-compatible typing and construct ivar accesses
  using the actual current interface layout and self value. Do not synthesize
  an instance or remove checks for arbitrary unrelated object conversions.
- [ ] Match only the proven active-implementation helper field-access rule.
  Preserve unrelated private access; narrow inheritance/category handling to
  observed controls. Test reads, writes, assignments and return values.
- [ ] Commit and push after Sema and CodeGen controls pass.

## Task 3: Historical runtime lookup declarations

- [ ] Lazily supply object-returning unprototyped declarations for
  objc_getClass/objc_getMetaClass only where the approved historical mode and
  absence of a visible declaration permit them. Preserve genuine prototypes
  and diagnose incompatible redeclarations.
- [ ] Test default argument promotion, return ABI, declaration visibility and
  strict-mode behavior. Check generated M68k IR/objects, not acceptance alone.
- [ ] Commit and push the bounded runtime lookup change.

## Task 4: Original consumers and integration

- [ ] Run focused existing ObjC Sema/CodeGen/driver suites with the unchanged
  defaults, plus the new mode's positive and negative controls.
- [ ] Compile the relevant byte-identical original AppKit sources at O0 using
  a private validated compiler. Root owns maintained overlay changes and guest
  acceptance; report exact arguments, hashes and remaining diagnostics.
- [ ] Obtain independent spec and code-quality review; resolve findings before
  root rebases/integrates the feature and updates the shared compiler.

Build only under `/mnt/build/llvm`. The shared source/compiler are read-only to
implementation agents. Reuse a private validation build safely; do not combine
new LangOptions layout with stale Clang libraries or mutate shared archives.
Coordinate resources with the independent #282 backend/linker agent. No fresh
paid-provider budget is implied. Python is authorized only for the existing
llvm-lit runner. Every commit is pushed; integration uses rebasing and no PR.
