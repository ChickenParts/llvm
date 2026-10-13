// RUN: %clang -### -std=gnu89 -fgnu-lvalue-casts -c %s 2>&1 | FileCheck %s
// RUN: %clang -std=gnu89 -fgnu-lvalue-casts -fsyntax-only %s

// CHECK: "-fgnu-lvalue-casts"
int value;

int assign_through_cast(void) { return (int)value = 1; }
