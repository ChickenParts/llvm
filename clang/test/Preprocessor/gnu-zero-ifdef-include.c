// RUN: %clang_cc1 -std=gnu89 -fgnu-zero-ifdef -E -I %S/Inputs/gnu-zero-ifdef %s | FileCheck %s
// RUN: %clang -std=gnu89 -fgnu-zero-ifdef -M -I %S/Inputs/gnu-zero-ifdef %s | FileCheck %s --check-prefix=DEP
// CHECK-COUNT-2: int repeated_header;
// DEP: repeated.h
#include "repeated.h"
#include "repeated.h"
