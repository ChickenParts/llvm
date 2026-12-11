// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny \
// RUN:   -std=gnu23 -ffreestanding -flto -Oz -S -emit-llvm %s -o - \
// RUN:   | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny \
// RUN:   -std=gnu23 -ffreestanding -Oz -c %s -o %t.o
// RUN: llvm-objdump -dr --mattr=+16bit-mode %t.o | FileCheck %s
// RUN: llvm-nm --print-size %t.o | FileCheck %s --check-prefix=SIZE
// SIZE: {{[0-9a-f]+}} 00000{{[01][0-9a-f][0-9a-f]}} T dispatch_overflow{{$}}

#include <ia16intrin.h>

volatile ia16_dispatched_far_control_t cpu;
extern unsigned short stack_top[];

void word_handler(ia16_dispatched_far_regs16_ptr_t regs) {
  regs->ax = 42;
  regs->flags |= 1;
}
__attribute__((target("arch=i386")))
void full_handler(ia16_dispatched_far_regs32_ptr_t regs) {
  regs->eax = (regs->eax & 0xffff0000UL) | 42;
  regs->flags &= (unsigned short)~1;
}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler)]]
void dispatch(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler, 0x80)]]
void dispatch_overflow(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler, 0)]]
void dispatch_overflow_zero(void) {}

// IR: @llvm.used = appending global
// IR-SAME: @cpu
// IR-SAME: @dispatch
// IR-SAME: @full_handler
// IR-SAME: @word_handler
// IR: define{{.*}} void @dispatch() addrspace(1) #[[ATTR:[0-9]+]]
// IR: define{{.*}} void @dispatch_overflow() addrspace(1) #[[OVERFLOW_ATTR:[0-9]+]]
// IR: define{{.*}} void @dispatch_overflow_zero() addrspace(1) #[[ZERO_ATTR:[0-9]+]]
// IR: attributes #[[ATTR]] = { {{.*}}naked
// IR-SAME: "ia16-dispatched-far-control"="cpu"
// IR-SAME: "ia16-dispatched-far-legacy"="word_handler"
// IR-SAME: "ia16-dispatched-far-stack-stride"="512"
// IR-SAME: "ia16-dispatched-far-stack-top"="stack_top"
// IR-SAME: "ia16-dispatched-far-wide"="full_handler"
// IR: attributes #[[OVERFLOW_ATTR]] = { {{.*}}"ia16-dispatched-far-overflow-code"="128"
// IR: attributes #[[ZERO_ATTR]] = { {{.*}}"ia16-dispatched-far-overflow-code"="0"
// CHECK-LABEL: <dispatch>:
// CHECK-NEXT: eb 03
// CHECK-NEXT: 90
// CHECK-NEXT: 90
// CHECK-NEXT: 90
// CHECK: lretw
// CHECK: lretw
// CHECK: lretw
// CHECK-LABEL: <dispatch_overflow>:
// CHECK-NEXT: eb 03
// CHECK-NEXT: 90
// CHECK-NEXT: 90
// CHECK-NEXT: 90
// CHECK: b8 00 00{{.*}}movw
// CHECK-NEXT: b3 80{{.*}}movb
// CHECK-NEXT: popfw
// CHECK-NEXT: stc
// CHECK-NEXT: lretw
// CHECK-LABEL: <dispatch_overflow_zero>:
// CHECK: b8 00 00{{.*}}movw
// CHECK-NEXT: b3 00{{.*}}movb
// CHECK-NEXT: popfw
// CHECK-NEXT: stc
// CHECK-NEXT: lretw
