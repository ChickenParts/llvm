# Kernel language compatibility implementation plan

> **For agentic workers:** Use subagent-driven development; root owns builds,
> integration and independent acceptance. User approved both written designs
> on 2026-10-18. Never rewrite original NeXT sources or generated output.

**Goal:** Implement the approved default-off #184 conditional assignment and
#186 right-to-left argument modes, preserving default and C++ behavior.

**Architecture:** Reuse PseudoObjectExpr for RHS-first selected-arm stores and
existing EmitCallArgs ForceRightToLeft for evaluation without ABI reordering.

**Tech stack:** Clang C++/TableGen, LLVM lit, Ruby/Ninja, original NeXT guest.

- [x] Conditional task: add failing independent Sema/CodeGen tests, prove
  baseline rejection, implement bounded simple-assignment support in
  `clang/lib/Sema/SemaExpr.cpp`, retain bitfield widths/qualifiers and one-time
  RHS-before-condition/selected-arm sequencing. Own new conditional tests.
- [x] Argument-order task: baseline order controls, implement C call and ObjC
  message argument order selection in `CGExpr.cpp`/`CGObjC.cpp`; preserve
  receiver/callee sequencing, nested calls and ABI parameter order. Own new
  order tests at O0/O1/O2 and runtime fixtures.
- [x] Root options: default-off language bits and BoolFOptions, driver/cc1
  controls and documentation; C++ ignores conditional mode and rejects order
  option as designed. Root owns LangOptions/Options/CompilerInvocation edits.
- [x] Freeze source, root incremental Ninja Clang build; agent independent
  reviews, focused lit/runtime controls, relevant broader suites and M68k
  MC/codegen. Confirm PCH compatibility bits and disable/last-option behavior.
- [x] Guest refresh: current-compiler original config, MIG and genassym;
  execute original tools, inspect generated values and preserve old receipts.
- [x] Compile original pmap/ioconf, classify remaining declaration compatibility gaps;
  report exact remaining kernel object/link/boot gates with no source adapters.
- [x] Commit/push each qualified change, rebase into metachicken, update and
  test the shared compiler incrementally, update #184/#186/#187/#97/#193.
