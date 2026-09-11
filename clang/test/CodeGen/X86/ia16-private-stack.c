// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
extern unsigned short bottom[], top[], scratch[6];
// CHECK-LABEL: define{{.*}} x86_intrcc void @private_irq(
// CHECK-SAME: ptr addrspace(2){{.*}}byref(%struct.frame_t)
// CHECK-SAME: #[[ATTR:[0-9]+]]
[[clang::ia16_private_stack(bottom,top,scratch), gnu::interrupt]]
void private_irq(frame_ptr_t f) { f->flags |= 1; }
extern volatile unsigned long saved_vector;
// CHECK-LABEL: define{{.*}} x86_intrcc void @chain_irq(
// CHECK: [[VECTOR:%.*]] = load volatile i32, ptr @saved_vector
// CHECK-NEXT: [[LO:%.*]] = trunc i32 [[VECTOR]] to i16
// CHECK-NEXT: [[SHIFT:%.*]] = lshr i32 [[VECTOR]], 16
// CHECK-NEXT: [[HI:%.*]] = trunc i32 [[SHIFT]] to i16
// CHECK-NEXT: call addrspace(1) void @llvm.x86.ia16.iret.tailchain(i16 [[LO]], i16 [[HI]])
// CHECK-NEXT: unreachable
[[clang::ia16_private_stack(bottom,top,scratch), gnu::interrupt]]
void chain_irq(frame_ptr_t f) { __builtin_ia16_iret_tailchain(saved_vector); }

// CHECK: attributes #[[ATTR]] = {{.*}}"disable-tail-calls"="true"
// CHECK-SAME: "ia16-private-stack"
// CHECK-SAME: "ia16-private-stack-bottom"="bottom"
// CHECK-SAME: "ia16-private-stack-scratch"="scratch"
// CHECK-SAME: "ia16-private-stack-top"="top"
