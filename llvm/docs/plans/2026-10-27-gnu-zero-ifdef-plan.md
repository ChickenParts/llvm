# GNU Zero Ifdef Implementation Plan

**Goal:** Allow original RLD source's `#ifdef 0` in explicitly opted-in GNU89 C and Objective-C without weakening other preprocessing diagnostics.

**Architecture:** Add a default-off language option forwarded by the driver. Recognize only an unexpanded, sole numeric token spelled `0` in `#ifdef` and `#ifndef`, evaluate it as an absent macro, and report it to preprocessing observers as an evaluated conditional rather than a macro reference. Preserve normal macro-name parsing, include-guard optimization, conditional nesting, and skipped-block handling for other directives.

**Tech Stack:** Clang options, lexer/preprocessor, LLVM lit and Ninja.

### Steps

- [x] Add preprocessor tests for enabled `#ifdef 0` and `#ifndef 0`, nested and skipped blocks, comments, macro identifiers, and included headers. Run against the existing compiler and record the expected failure before implementation.
- [x] Add negative tests for default and explicitly disabled mode, C89, GNU99, C++, malformed or extra tokens, `#elifdef`, numeric definitions and `defined(0)`; add driver tests for forwarding and last-option-wins.
- [x] Add `GNUZeroIfdef` to `clang/include/clang/Basic/LangOptions.def` and `-f[no-]gnu-zero-ifdef` to `clang/include/clang/Options/Options.td`; gate behavior on GNU mode, pre-C99, and non-C++.
- [x] Implement narrow operand handling in `clang/lib/Lex/PPDirectives.cpp`; ensure callbacks receive a conditional expression, not a null macro identifier, and do not treat it as an include guard.
- [x] Document exact supported scope in `clang/docs/LanguageExtensions.md`.
- [x] Build private Clang with `ninja -C /mnt/build/llvm/gnu-prototype-feature-build-20261027 -j2 clang`, run targeted lit and relevant existing preprocessor tests, record results, commit, and push.

### Validation

The old private compiler rejected the enabled fixture with `macro name must be an identifier` at each active zero operand; its strict and malformed-operand fixtures passed. The new lit tests also failed on the old compiler because the option was unknown. The initial new-compiler run exposed missing driver forwarding, which was then implemented with `Args.addOptInFlag`.

`ninja -C /mnt/build/llvm/gnu-prototype-feature-build-20261027 -j2 clang` completed. The private lit suite at `/mnt/build/llvm/gnu-zero-ifdef-lit/test` ran the three new preprocessor tests, the new driver test, and the existing `ifdef-recover.c` and `elifdef.c` tests: 6 passed. The lit logs are in `/mnt/build/llvm/gnu-zero-ifdef-lit/`.
