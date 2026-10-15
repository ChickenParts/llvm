// RUN: %clang_cc1 -triple m68k-unknown-nextstep -std=gnu89 -fnext-pointer-target-qualifier-compat -emit-llvm -o - %s | FileCheck %s

extern void after_call(void);

extern volatile void legacy_stop(void);
void direct_volatile_call(void) {
  legacy_stop();
  after_call();
}

extern void stop_then_volatile(void);
extern volatile void stop_then_volatile(void);
void call_stop_then_volatile(void) {
  stop_then_volatile();
  after_call();
}

extern volatile void volatile_then_stop(void);
extern void volatile_then_stop(void);
void call_volatile_then_stop(void) {
  volatile_then_stop();
  after_call();
}

typedef volatile void (*indirect_stop_type)(void);
extern indirect_stop_type indirect_stop;
void indirect_volatile_call_can_return(void) {
  indirect_stop();
  after_call();
}

static void callback(void) {}
static const void (*callback_table[])() = {callback};
void qualified_void_callback_can_return(void) {
  callback_table[0]();
  after_call();
}

// Direct volatile-void declarations preserve the historical no-return
// contract through the direct FunctionDecl. Indirect function-pointer calls
// remain ordinary calls and keep the following call reachable.
// CHECK-LABEL: define{{.*}} void @direct_volatile_call()
// CHECK: call void @legacy_stop()
// CHECK-NEXT: unreachable
// CHECK-NOT: call void @after_call()

// CHECK-LABEL: define{{.*}} void @call_stop_then_volatile()
// CHECK: call void @stop_then_volatile()
// CHECK-NEXT: unreachable
// CHECK-NOT: call void @after_call()

// CHECK-LABEL: define{{.*}} void @call_volatile_then_stop()
// CHECK: call void @volatile_then_stop()
// CHECK-NEXT: unreachable
// CHECK-NOT: call void @after_call()

// CHECK-LABEL: define{{.*}} void @indirect_volatile_call_can_return()
// CHECK: call void %{{.*}}()
// CHECK: call void @after_call()
// CHECK: ret void

// CHECK-LABEL: define{{.*}} void @qualified_void_callback_can_return()
// CHECK: call void %{{.*}}()
// CHECK: call void @after_call()
// CHECK: ret void
