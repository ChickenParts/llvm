// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O0 -S %s -o - | FileCheck %s --check-prefixes=CHECK,STACKO0
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O2 -S %s -o - | FileCheck %s --check-prefixes=CHECK,STACKO2
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm ' --implicit-check-not='"ia16-interrupt-service32-chain"'
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -O2 -mllvm -verify-machineinstrs -S %s -o /dev/null
#include <ia16intrin.h>

static_assert(sizeof(ia16_interrupt_registers32_t) == 28);

[[clang::ia16_interrupt_service32]]
__attribute__((target("arch=i386,no-x87")))
static void e820_service(ia16_saved_registers_ptr_t saved,
                         ia16_interrupt_frame_ptr_t frame,
                         ia16_interrupt_registers32_ptr_t state) {
  volatile __ia16_u32 pressure[6];
  pressure[0] = state->eax;
  pressure[1] = state->ebx;
  pressure[2] = state->ecx;
  pressure[3] = state->edx;
  pressure[4] = state->eax ^ state->ebx;
  pressure[5] = state->ecx ^ state->edx;

  if (state->eax == 0xe820UL && state->edx == 0x534d4150UL) {
    state->eax = 0x10203040UL;
    state->ebx = 0x11223344UL;
    state->ecx = 0x55667788UL;
    state->edx = 0x99aabbccUL;
    ia16_intrchain32(0xf0001234UL, state);
  }

  state->eax ^= pressure[0];
  state->ebx ^= pressure[1];
  state->ecx ^= pressure[2];
  state->edx ^= pressure[3];
  frame->flags ^= (unsigned short)(pressure[4] ^ pressure[5]);
  (void)saved;
}

[[gnu::interrupt]] void int15_handler(ia16_interrupt_frame_ptr_t frame) {
  ia16_saved_registers_ptr_t saved = ia16_interrupt_registers();
  if (saved->ax == 0xe820) {
    ia16_interrupt_registers32_t state;
    e820_service(saved, frame,
                 (ia16_interrupt_registers32_ptr_t)&state);
  } else if ((saved->ax & 0xff00) == 0x8800) {
    saved->ax = 0x0040;
  } else if ((saved->ax & 0xff00) == 0xe800) {
    saved->ax = 0x0000;
  } else {
    __ia16_regs legacy = {saved->ax, saved->bx, saved->cx, saved->dx,
                          saved->si, saved->di, saved->bp, saved->ds,
                          saved->es, frame->flags};
    ia16_intrchain(0xf0004321UL, &legacy);
    saved->ax = legacy.ax;
    frame->flags = legacy.flags;
  }
}

// The dispatcher and its interrupt epilogue are built for 8086, while the
// out-of-line helper owns a separate 386 service ABI.
// CHECK-LABEL: int15_handler:
// CHECK-NOT: movl
// CHECK-NOT: pushl
// CHECK: {{(cmpw|subw)}}
// CHECK: callw e820_service
// CHECK-NOT: movl
// CHECK-NOT: pushl
// CHECK: lretw
// CHECK-NOT: movl
// CHECK-NOT: pushl
// CHECK: iretw

// Entry lowering captures the full four register values before helper body
// code. Only AX/BX need private snapshots while the bridge is built; CX/DX
// remain untouched until their original values are stored into the state.
// State and frame accesses use SS even though DS can differ. BP-based
// operands may omit the redundant SS override because SS is their default.
// CHECK-LABEL: e820_service:
// CHECK-NOT: movl
// The service frame includes the fixed bridge and C spills. Optimized
// dword arithmetic needs one fewer spill than the split-word lowering.
// STACKO0: subw $84, %sp
// STACKO2: subw $76, %sp
// CHECK: movl %eax, {{(%ss:)?}}{{.*}}(%bp)
// CHECK-NEXT: movl %ebx, {{(%ss:)?}}{{.*}}(%bp)
// CHECK-NEXT: movl %esi, {{(%ss:)?}}{{.*}}(%bp)
// CHECK-NEXT: movl %edi, {{(%ss:)?}}{{.*}}(%bp)
// CHECK-NEXT: movl %ebp, {{(%ss:)?}}{{.*}}(%bp)
// CHECK: movw {{(%ss:)?}}4(%bp), %di
// CHECK: movw {{(%ss:)?}}6(%bp), %si
// CHECK: movw {{(%ss:)?}}8(%bp), %bx
// The dword store order still matches the original state construction order.
// CHECK: movl {{(%ss:)?}}{{.*}}(%bp), %eax
// CHECK-NEXT: movl %eax, %ss:4(%bx)
// CHECK-NEXT: movw %ss:4(%di), %ax
// CHECK-NEXT: movw %ax, %ss:4(%bx)
// CHECK-NEXT: movl {{(%ss:)?}}{{.*}}(%bp), %eax
// CHECK-NEXT: movl %eax, %ss:16(%bx)
// CHECK-NEXT: movw %ss:10(%di), %ax
// CHECK-NEXT: movw %ax, %ss:16(%bx)
// CHECK-NEXT: movl %ecx, %ss:8(%bx)
// CHECK-NEXT: movw %ss:6(%di), %ax
// CHECK-NEXT: movw %ax, %ss:8(%bx)
// CHECK-NEXT: movl %edx, %ss:12(%bx)
// CHECK-NEXT: movw %ss:8(%di), %ax
// CHECK-NEXT: movw %ax, %ss:12(%bx)
// CHECK: callw
// CHECK: lretw
// CHECK: pushl %eax
// CHECK: popl %eax
// CHECK: movw %ss:26(%bx), %ax
// CHECK: movw %ax, %ss:4(%si)
// CHECK: movl %ss:{{.*}}(%bx), %eax
// CHECK-NEXT: movl %ss:{{.*}}(%bx), %ecx
// CHECK-NEXT: movl %ss:{{.*}}(%bx), %edx
// CHECK-NEXT: movl %ss:{{.*}}(%bx), %ebx
// CHECK-NEXT: movl {{(%ss:)?}}{{.*}}(%bp), %esi
// CHECK-NEXT: movl {{(%ss:)?}}{{.*}}(%bp), %edi
// CHECK-NEXT: movl {{(%ss:)?}}{{.*}}(%bp), %ebp
// CHECK-NEXT: popw %bp
// CHECK-NEXT: retw

// Interprocedural optimization must retain all three fixed stack arguments;
// the entry pseudo reads them even if the C body does not use them all.
// IR-LABEL: define internal x86_ia16_intr_service32cc void @e820_service
// IR-SAME: ptr addrspace(2)
// IR: call{{.*}} void @llvm.x86.ia16.firmware.frame32{{.*}}i8 1)
// IR: attributes #[[SERVICE_ATTR:[0-9]+]] = { noipa noinline
