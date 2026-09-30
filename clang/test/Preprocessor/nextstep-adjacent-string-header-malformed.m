// RUN: %clang_cc1 -triple m68k-apple-nextstep3.1 -E -P -verify=NEXT -I %S/Inputs/nextstep-adjacent-string-header %s | FileCheck %s

#include <architecture/ARCH_INCLUDE.h>
#include ARCH_INCLUDE(architecture/, include.h) trailing_token // NEXT-warning {{extra tokens at end of #include directive}}
#include ARCH_INCLUDE(architecture/, include.h) "trailing.h" // NEXT-warning {{extra tokens at end of #include directive}}
NEXTSTEP_INCLUDE_MARKER
NEXTSTEP_INCLUDE_MARKER

// CHECK: 101
// CHECK-NEXT: 101
