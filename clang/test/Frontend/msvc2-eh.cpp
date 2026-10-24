// RUN: not %clang_cc1 -triple i686-unknown-linux-gnu -x c++ -fmsvc2-eh -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
// RUN: not %clang_cc1 -triple i686-pc-windows-msvc -x c -fmsvc2-eh -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=BAD-LANGUAGE
// RUN: not %clang_cc1 -triple i686-pc-windows-msvc -x c++ -fmsvc2-eh -frtti -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=BAD-RTTI

// Keep cc1 validation separate from the Driver suite, which forbids %clang_cc1.
// BAD-TARGET: error: unsupported option '-fmsvc2-eh' for target
// BAD-LANGUAGE: error: unsupported option '-fmsvc2-eh' for language mode
// cc1 exposes -fno-rtti, not the driver's positive -frtti option.
// BAD-RTTI: error: unknown argument: '-frtti'

int msvc2_eh_frontend_input;
