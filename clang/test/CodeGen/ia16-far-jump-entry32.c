// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small -std=c23 \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -std=c23 \
// RUN:   -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables \
// RUN:   -O2 -mllvm -verify-machineinstrs -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -std=c23 \
// RUN:   -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables \
// RUN:   -Oz -mllvm -verify-machineinstrs -S -o - %s | FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

extern unsigned char __far_jump_stack_top[] __attribute__((aligned(2)));
volatile unsigned long far_jump_observed;

// IR-LABEL: define dso_local void @far_jump_entry(ptr addrspace(2) noundef %state)
// IR-SAME: #[[ENTRY_ATTR:[0-9]+]]
// IR: load i32, ptr addrspace(2) %state
// IR: attributes #[[ENTRY_ATTR]] = {{.*}}noreturn{{.*}}"disable-tail-calls"="true"{{.*}}"ia16-far-jump-entry32-data-segment"="1"{{.*}}"ia16-far-jump-entry32-stack-segment"="1"{{.*}}"ia16-far-jump-entry32-stack-top"="__far_jump_stack_top"{{.*}}
// ASM-LABEL: far_jump_entry:
// ASM: pushfl
// ASM: cli
// ASM: pushal
// ASM: pushw %ds
// ASM: pushw %es
// ASM: pushw %fs
// ASM: pushw %gs
// ASM: pushw %ss
// ASM: pushw %cs
// ASM: movw %ss:2(%bp), %ax
// ASM: movw %ax, %fs
// ASM: movw %cs, %ax
// ASM: movw %ax, %ds
// ASM: movw %cs, %ax
// ASM: movw %ax, %es
// ASM: movw $__far_jump_stack_top, %di
// ASM: movw %cs, %ax
// ASM: movw %ax, %ss
// ASM-NOT: lret
// ASM-NOT: iret
// ASM-NOT: ret
[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void far_jump_entry(ia16_far_jump_entry32_state_ptr_t state) {
  far_jump_observed = state->eax;
  for (;;) {
  }
}
