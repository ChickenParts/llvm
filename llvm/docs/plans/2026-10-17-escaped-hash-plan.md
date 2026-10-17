# GNU escaped-hash implementation plan

Approved design: 2026-10-17-escaped-hash-design.md (user approved the exact draft).
Use subagent-driven development. Native implementation: Luna xhigh. Root owns
builds, unchanged consumer acceptance, independent review and integration.

Goal: explicit CPP compatibility for original GNU macro \# handling, preserving
NeXT sources and default behavior. Architecture: normalize only escaped literal
hash tokens in macro replacement lists; no MC or source transformations.

- [x] Add failing Clang preprocessing tests under clang/test/Preprocessor and
  driver forwarding/last-option tests under clang/test/Driver. Cover function/
  object macros, ordinary #/##, literals, logical adjacency/splicing, malformed
  hashes, default/disabled behavior, Objective-C and assembler-with-cpp.
  Existing shared Clang is the pre-change control; new flag must initially fail.
- [x] Add GNUEscapedHash LangOption in clang/include/clang/Basic/LangOptions.def;
  define positive/negative option in clang/include/clang/Options/Options.td;
  forward explicitly in clang/lib/Driver/ToolChains/Clang.cpp following existing
  opt-in GNU compatibility flags. Modify clang/lib/Lex/PPDirectives.cpp macro
  reading to drop only the escaping backslash and preserve a literal hash token.
  Keep normal operators/default paths unchanged; check macro token spacing,
  stringification of replacement arguments and macro redefinition behavior.
- [x] Root incrementally builds isolated compiler and tools with
  ninja -C /mnt/build/llvm/ce-arm-validation-20261011 -j 8 clang llvm-mc FileCheck.
  Run existing authorized llvm-lit on new tests and related preprocessing tests;
  check C/Objective-C/assembler modes and actual M68k instruction encoding.
- [x] Review against approved scope, then code-quality review. Fix findings and
  rerun affected checks before consumer acceptance.
- [x] Use a separate original kernel consumer build against feature compiler,
  preserving immutable previous MIG/assym receipts. Qualify regenerated outputs
  if compiler input/receipt changes require it; never edit them. Try unchanged
  kalloc/trap/libc/monitor and locore; distinguish cleared #185 symptoms from
  remaining compiler contracts or target assembly gaps. Record actual results.
- [ ] Commit and immediately push compiler/tests/report, integrate by rebase,
  push metachicken, incrementally update the shared compiler using maintained
  Ninja targets, rerun relevant checks and update #185/#97 with bounded evidence.

All builds/artifacts under /mnt/build/llvm. No Python except the already-approved
maintained LLVM lit runner. No program timeouts, source edits, merge commits,
PRs, shared experimental configuration changes or extra paid model spend.
