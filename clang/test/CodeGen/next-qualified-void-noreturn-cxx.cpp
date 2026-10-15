// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c++17 -fnext-pointer-target-qualifier-compat -emit-llvm -o - %s | FileCheck %s

extern volatile void direct_stop(void);
extern void after_call(void);

void cxx_volatile_call(void) {
  direct_stop();
  after_call();
}

// The C-only NeXT mode does not assign its direct-function no-return
// interpretation in C++.
// CHECK-LABEL: define{{.*}} void @_Z17cxx_volatile_callv()
// CHECK: call void @_Z11direct_stopv()
// CHECK: call void @_Z10after_callv()
// CHECK: ret void
