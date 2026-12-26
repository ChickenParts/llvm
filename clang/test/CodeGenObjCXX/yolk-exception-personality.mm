// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -x objective-c -triple x86_64-unknown-none-elf -fobjc-runtime=yolk-1.0 -fexceptions -DYOLK_C_CLEANUP -emit-llvm -o - %s | FileCheck %s --check-prefix=C
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -fobjc-runtime=yolk-1.0 -fexceptions -fcxx-exceptions -emit-llvm -o /dev/null %s
// RUN: not %clang_cc1 -triple x86_64-unknown-none-elf -fobjc-runtime=yolk-1.0 -fexceptions -fobjc-exceptions -DYOLK_OBJC_THROW -emit-llvm -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=THROW

#if defined(YOLK_C_CLEANUP)
extern void cleanup_int(int *);
extern void may_throw(void);

// C-LABEL: define{{.*}} @with_c_cleanup(
// C-SAME: personality ptr @__gcc_personality_v0
// C: invoke void @may_throw(
// C: landingpad
void with_c_cleanup(void) {
  int value __attribute__((cleanup(cleanup_int))) = 0;
  may_throw();
}
#elif defined(YOLK_OBJC_THROW)
void objc_throw(id object) {
  @throw object;
}
// THROW: error: Yolk Objective-C ABI v1: unsupported @throw
#else
struct Cleanup {
  ~Cleanup();
};

extern void may_throw();

// CHECK-LABEL: define{{.*}} @_Z12with_cleanupv(
// CHECK-SAME: personality ptr @__gxx_personality_v0
// CHECK: invoke void @_Z9may_throwv(
// CHECK: landingpad
void with_cleanup() {
  Cleanup cleanup;
  may_throw();
}
#endif
