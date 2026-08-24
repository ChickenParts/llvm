// RUN: %clang_cc1 -triple m68k-apple-classic-elf -target-cpu M68000 -E -dM %s | FileCheck %s --check-prefix=CLASSIC
// RUN: %clang_cc1 -triple m68k-apple-classic-elf -target-cpu M68000 -fsyntax-only -verify %s
// expected-no-diagnostics

// CLASSIC-DAG: #define __APPLE__ 1
// CLASSIC-DAG: #define __CLASSIC_MAC_OS__ 1
// CLASSIC-DAG: #define __MACOS_CLASSIC__ 1
// CLASSIC-DAG: #define __MC68K__ 1
// CLASSIC-DAG: #define __m68k__ 1
// CLASSIC-DAG: #define __macintosh 1
// CLASSIC-DAG: #define __macintosh__ 1
// CLASSIC-DAG: #define macintosh 1
// CLASSIC-NOT: #define __MACH__

#pragma options align=mac68k
struct ClassicMacRecord {
  char tag;
  long value;
};
#pragma options align=reset
