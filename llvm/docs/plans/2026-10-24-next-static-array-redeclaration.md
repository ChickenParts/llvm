# NeXT static array redeclaration implementation plan

Goal: compile the unchanged original ANSI `strftime.c` at O0/O1 while
preserving its eight private caches' internal linkage and original initialization.

The user approved continuing the default-off compatibility work after the
original-source audit. Review of the earlier local design found unnecessary
source-shape restrictions: archived GCC accepts tentative as well as initialized
static definitions, and its storage rule is independent of pointee spelling.
Use the existing C/Objective-C-only `-fgnu-static-redecl` mode rather than add
another flag. Its function behavior stays unchanged. Extend it only for
file-scope fixed-bound arrays following an explicit extern-only declaration
chain, with matching bounds and ordinary successful type merging. No previous
definition, incomplete bound, block scope or TLS transition is admitted. Keep
the object-qualifier mode independent. The existing
`-fnext-pointer-target-qualifier-compat` mode separately handles the original
array element pointer qualifiers; neither flag implies the other.

The new array exception is disabled in pedantic modes. Its canonical VarDecl
becomes static only after ordinary variable merge checks succeed. Invalidate
cached linkage throughout the redeclaration chain, including declarations used
by address initializers and functions emitted before the static definition.
Keep the original initializer and selected merged type. No consumer source,
header or assembly changes are authorized.

Alternatives: a separate array flag duplicates the existing opt-in linkage
control; coupling the type relaxation to storage would bypass an independent
compatibility boundary. Broadening all object redeclarations is outside this
bounded array qualification. Archived GCC source analysis is an inference,
not execution of an old compiler binary.

## Steps

- [x] Add Sema and IR regressions in
  `clang/test/{Sema,CodeGen}/gnu-static-array-redecl.c`. Reproduce the existing
  static-after-external error with both current compatibility options.
- [x] Add an array-specific predicate and successful-merge linkage update in
  `clang/lib/Sema/SemaDecl.cpp`. Do not change Sema interfaces or language-option
  representations. Require original fixed bounds before type merging can
  complete an otherwise incomplete array.
- [x] Incrementally build candidate `clang` with Ninja. Run the new regressions
  and existing static-redecl, object-qualifier and pointer-compatibility tests.
  Verify defaults, explicit disable, C++, pedantic, scalar, prior definition,
  bound/type mismatch, incomplete arrays and TLS controls.
- [x] Compile original `libc/ansi/strftime.c` at O0/O1 using the existing pinned
  sysroot/include/profile plus the two independent flags. Hash original inputs
  before/after and inspect all eight cache symbols for local linkage.
- [x] Document the extension in `clang/docs/LanguageExtensions.md`, then review,
  commit and immediately push the feature branch. Integrate by rebasing a
  root-owned copy onto metachicken only after tests and original-source checks.
- [x] Update the shared source/build incrementally with Ninja and recheck the
  focused regression. Building/qualifying a complete 42-member ANSI archive
  remains a separate next milestone; no runtime claim follows from compilation.

Validation source: `/mnt/build/llvm/issue85-i386-bswap` on root-owned
`work/root-next-extern-static-array-20261024`.
Build: `/mnt/build/llvm/ce-arm-validation-20261011`.
Evidence: `/mnt/build/llvm/next217-static-array-20261024/`.

## Candidate results

The three new regression files failed with the previous compiler at the
expected static-after-external diagnostics. The candidate was built in 16
incremental Ninja steps. All 20 related Sema/CodeGen/Driver tests pass, including
the existing function-definition, C++, object-qualifier and pointer-target
compatibility tests and new array controls.

Original `strftime.c` compiles at O0/O1. Eleven measured original/SDK/resource
inputs retain their hashes in each profile. All eight caches have local object
symbols; at O1 LLVM scalarizes the three single-element caches and names them
with `.0` suffixes, so acceptance checks local optimized descendants as well
as exact names. Object SHA-256 values are:

```text
O0 416f62030047101b1cda3fab83d3ef994b775ceb101198933d95d8da12b7147f
O1 674b6aec47880bb567fdc3d542de114b3ab38f213a01a4a366a56e4048e13e23
```

The subsequent external CMake/Ninja candidate compiles **all 42 original ANSI
translation units at both O0 and O1**, with 96 measured inputs unchanged per
profile. Only `strftime.c` receives the two compatibility options; only
`localeconv.c` receives its existing qualified pointer-compatibility option and
matching kernel header search. No diagnostic demotion or source/header copy,
adapter or rewrite was introduced. Logs retain the original visible warnings.

Its diagnostic archives contain exactly 42 members in CMake source-list order:

```text
O0 219171d288334e7c7134a7da6a6dde83378415a531c881732aef1d5ec3712e70
O1 c5a2dd1cabf925712b12448115de73f539c7f0ab5d6dfef81a368d4ec0d9108d
```

The original Makefile uses `lorder $(OBJS) | tsort` before `ar cr`. These
diagnostic archives do **not** establish that historical ordering, genuine
indirection processing, coherent full-libc ownership, a maintained ANSI source
target in the canonical overlay, linking or guest behavior. Those are the next
archive/runtime acceptance gates under #217. Receipts:
`original-receipt.json` and `ansi-candidate/receipt.json` in the evidence root.

## Integration and shared compiler

Independent review found no compiler correctness blockers. It additionally
checked earlier function and later block-extern references to the internal
array. Documentation now explicitly distinguishes `-pedantic` and
`-pedantic-errors` from merely enabling a pedantic warning group.

The feature commit `98f228e887b581c16a1cb871ee00957b752733e7` was pushed on
`work/root-next-extern-static-array-20261024`, integrated by rebase onto
`metachicken` and pushed there. The shared source/build was updated incrementally
in 16 Ninja steps, with no configuration change. Its compiler reports that
revision. All 20 related tests pass on the shared compiler as well.

Fresh shared-compiler original-source checks reproduce both `strftime` object
hashes and both 42-member diagnostic archive hashes above. All eight cache
symbols remain local, and 11/96 measured inputs respectively retain their
before/after hashes at each optimization level. No guest was launched for this
compile milestone. Shared receipts:

```text
shared-original/original-receipt.json
23eb1c5ba99cdce69ab161b85fedd9df8135ef685cbd4091443db2f6900e31dc
shared-ansi/receipt.json
0f1706d31a3cf88005797990002ef6b3be3b466567692333bd8bb7918ba10839
```
