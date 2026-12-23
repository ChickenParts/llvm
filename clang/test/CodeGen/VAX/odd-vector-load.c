// REQUIRES: vax-registered-target
// RUN: %clang --target=vax-unknown-chickenos -O0 -mllvm -verify-machineinstrs -S %s -o %t
// RUN: %clang --target=vax-unknown-chickenos -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s
// RUN: %clang --target=vax-unknown-chickenos -Oz -mllvm -verify-machineinstrs -S %s -o %t

typedef char c3 __attribute__((ext_vector_type(3)));
typedef unsigned char c9 __attribute__((ext_vector_type(9)));
typedef int i2 __attribute__((ext_vector_type(2)));

// CHECK-LABEL: copy3:
// CHECK: movb
// CHECK: ret
void copy3(c3 *a, c3 *b) { *a = *b; }
// CHECK-LABEL: copy9:
// CHECK: movb
// CHECK: ret
void copy9(c9 *a, c9 *b) { *a = *b; }
// CHECK-LABEL: compare:
// CHECK: cmpl
// CHECK: cmpl
// CHECK: ret
void compare(i2 *a, i2 *b) { *a = *b > 1; }
