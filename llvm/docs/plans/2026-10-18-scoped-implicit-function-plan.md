# Scoped implicit-function compatibility implementation plan

> **For agentic workers:** Use subagent-driven development. Root owns options,
> builds, integration, independent consumer validation and publication. Luna
> owns Sema implementation/tests. User approved the written design 2026-10-18.

**Goal:** Qualify the three remaining #187 kernel C objects without modifying
original NeXT sources or weakening normal explicit declaration checking.

**Architecture:** A default-off C/ObjC option filters eligible call-created,
out-of-scope implicit function declarations before redeclaration-chain merging.
Earlier calls retain their own implicit types and ABI. Later visible declarations
form normal explicit chains. Existing prototype, builtin and linkage checks stay.

**Tech stack:** Clang C++/TableGen, maintained lit, Ruby/Ninja, original NeXT guest.

- [x] Add a failing Sema/CodeGen regression for three distinct-scope patterns;
  record baseline rejection using the isolated compiler. Own only SemaDecl.cpp
  and new Sema/CodeGen tests. Add same-scope, explicit-only, static and builtin
  controls. At O0/O1/O2 verify old int/no-prototype call vs new pointer/prototype
  call; exercise promotion-sensitive calls with existing GNU K&R mode.
- [x] Root adds `GNUImplicitFunctionRedeclarations` in LangOptions.def and
  `fgnu_implicit_function_redeclarations` BoolFOption beside existing GNU modes
  in clang/include/clang/Options/Options.td. Add driver forwarding in Clang.cpp,
  C++/ObjC++ positive-option rejection following the NeXT argument-order option,
  PCH/driver tests and LanguageExtensions documentation. Keep negative/default
  and last-option handling explicit.
- [x] Implement Sema filtering before function declaration merging for block
  linkage lookup and nonvisible locally-scoped extern recovery. Never clear an
  explicit visible previous prototype. Exclude builtins, same-scope candidates
  and static linkage changes. Never merge earlier calls into the new chain.
- [x] Root incremental Ninja build in the existing isolated validation build;
  focused lit, independent ABI/runtime oracle, broader declaration/GNU-mode/PCH
  suites and M68k MC/CodeGen. Spec review, then quality review; resolve findings.
- [x] Rebuild original config/MIG/genassym through maintained targets. Execute
  in owned guest and create genuinely fresh matching new-RELEASE receipts. Retain
  old evidence; never relabel receipts or weaken verification. Compile all 250 C
  and 3 assembly inputs plus ioconf, classify subsequent gates explicitly.
- [x] Commit/push qualified code immediately; rebase into current metachicken,
  push, update shared source/build with Ninja after isolated validation. Re-run
  relevant shared tests/consumer checks and builtins targets.
- [x] Publish evidence and accurate object/link/boot state to #187/#97. Complete
  only demonstrated acceptance; final version/swap/link/boot remain separate.
