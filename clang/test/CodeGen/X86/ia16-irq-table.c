// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -std=c23 -ffreestanding -Oz -mia16-ss-not-ds -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -std=c23 -ffreestanding -Oz -mia16-ss-not-ds -c -mllvm -verify-machineinstrs %s -o %t.o

#include <ia16intrin.h>

static volatile unsigned index;
static unsigned long target;
static unsigned segment, top;
static void service(unsigned slot, ia16_saved_registers_ptr_t regs,
                    ia16_interrupt_frame_ptr_t frame) {
  index = slot;
  ia16_chain_irq_on_stack(target, segment, top, regs, frame->flags);
}

// CHECK-LABEL: table:
// CHECK-NEXT: callw [[SHARED:.Ltmp[0-9]+]]
// CHECK-NEXT: callw [[SHARED]]
// CHECK-NEXT: callw [[SHARED]]
// CHECK-NEXT: [[SHARED]]:
// CHECK: cld
// CHECK: divw %cx
// CHECK: callw service
// CHECK: iretw
[[clang::ia16_irq_table(3, service)]] void table(void) {}

// CHECK-LABEL: service:
// CHECK: subw $18, %di
// CHECK: movw %dx, %ss
// CHECK-NEXT: movw %di, %sp
// CHECK: lretw
// CHECK: movw %ax, %ss
// CHECK-NEXT: movw %dx, %sp
// CHECK: popfw
unsigned long entry(unsigned slot) {
  return ia16_irq_table_entry(__builtin_ia16_read_cs(), table, slot);
}
