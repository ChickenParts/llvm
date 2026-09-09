// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsso-struct=big-endian -emit-llvm -o - %s | FileCheck %s

struct S {
  int value;
};

// GCC accepts -fsso-struct only for C/Objective-C. It must not change C++ class
// layout or member access semantics.
// CHECK-LABEL: define{{.*}} i32 @_Z4loadP1S
// CHECK: [[VALUE:%.*]] = load i32, ptr
// CHECK-NOT: llvm.bswap
// CHECK: ret i32 [[VALUE]]
int load(S *value) { return value->value; }
