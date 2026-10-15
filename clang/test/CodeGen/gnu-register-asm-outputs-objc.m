// RUN: %clang_cc1 -x objective-c -fobjc-runtime=macosx -triple m68k-apple-nextstep3.3 -O0 -fgnu-register-asm-outputs -emit-llvm %s -o - | FileCheck %s

void objc_register_output(void) {
  register int ret;
  __asm__ volatile("movw sr,%0" : "=dm"(ret));
  (void)(short)ret;
}

// CHECK-LABEL: define void @objc_register_output()
// CHECK: call i32 asm sideeffect "movw sr,$0", "=d"()
