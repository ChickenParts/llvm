// RUN: not %clang_cc1 -triple x86_64-apple-darwin -E -P -Wno-extra-tokens -I %S/Inputs/nextstep-adjacent-string-header %s 2>&1 | FileCheck %s

#define __ARCHITECTURE__ "m68k"
#include <architecture/ARCH_INCLUDE.h>
#include ARCH_INCLUDE(architecture/, include.h)

// CHECK: fatal error: 'architecture/' file not found
