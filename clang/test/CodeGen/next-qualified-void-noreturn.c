// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -fnext-pointer-target-qualifier-compat -emit-llvm -o - %s | FileCheck %s

extern volatile void direct_stop(void);
extern volatile void (*indirect_stop)(void);
extern const void (*const_callback)(void);
extern void after_call(void);

void direct_volatile_call(void) {
  direct_stop();
  after_call();
}

void indirect_volatile_call(void) {
  indirect_stop();
  after_call();
}

void indirect_const_call(void) {
  const_callback();
  after_call();
}

// Only a direct volatile-void function declaration carries the historical
// no-return contract. Qualifiers on callback pointer return types do not
// mark indirect calls as no-return or pure.
// CHECK-LABEL: define{{.*}} void @direct_volatile_call()
// CHECK: call void @direct_stop()
// CHECK-NEXT: unreachable
// CHECK-NOT: call void @after_call()

// CHECK-LABEL: define{{.*}} void @indirect_volatile_call()
// CHECK: call void %{{.*}}()
// CHECK: call void @after_call()
// CHECK: ret void

// CHECK-LABEL: define{{.*}} void @indirect_const_call()
// CHECK: call void %{{.*}}()
// CHECK: call void @after_call()
// CHECK: ret void
