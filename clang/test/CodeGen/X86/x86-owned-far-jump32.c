// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang --target=i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables \
// RUN:   -mgeneral-regs-only -O2 -mllvm -verify-machineinstrs -S -o - %s \
// RUN:   | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -fno-pic -fno-pie -fno-stack-protector -fno-asynchronous-unwind-tables \
// RUN:   -mgeneral-regs-only -Oz -mllvm -verify-machineinstrs -S -o - %s \
// RUN:   | FileCheck %s --check-prefix=ASM

#include <x86interruptintrin.h>

extern unsigned char far_jump_stack_top[] __attribute__((aligned(16)));
volatile unsigned int far_jump_observed;

// IR-DAG: @llvm.compiler.used = appending global [1 x ptr] [ptr @far_jump_entry]
// IR-LABEL: define dso_local void @far_jump_entry(ptr noundef %state)
// IR-SAME: #[[ENTRY_ATTR:[0-9]+]]
// IR: load i32, ptr %state
// IR: attributes #[[ENTRY_ATTR]] = {{.*}}noreturn{{.*}}"disable-tail-calls"="true"{{.*}}"x86-owned-far-jump32-data-selector"="32"{{.*}}"x86-owned-far-jump32-stack-selector"="40"{{.*}}"x86-owned-far-jump32-stack-top"="far_jump_stack_top"{{.*}}
// ASM-LABEL: far_jump_entry:
// ASM: pushfl
// ASM: cli
// ASM: pushal
// ASM: movw %ds, %ax
// ASM: movzwl %ax, %eax
// ASM: pushl %eax
// ASM: movl %esp, %ebx
// ASM-NOT: movw {{.*}}, %fs
// ASM: movl $32, %eax
// ASM: movw %ax, %ds
// ASM: movw %ax, %es
// ASM: movl $far_jump_stack_top, %edi
// ASM-NEXT: subl $52, %edi
// ASM-COUNT-8: movl %ss:
// ASM-COUNT-6: movw %ss:
// ASM: movl %ss:56(%ebx), %eax
// ASM-NOT: movw {{.*}}, %fs
// ASM-NOT: movl %fs:
// ASM: movl %edi, %edx
// ASM-NEXT: subl $16, %edx
// ASM: movl $40, %eax
// ASM: movw %ax, %ss
// ASM-NEXT: movl %edx, %esp
// ASM: cld
// ASM-NOT: iret
// ASM-NOT: ret
[[clang::x86_owned_far_jump32(far_jump_stack_top, 32, 40)]]
[[noreturn]] void far_jump_entry(x86_owned_far_jump32_state_t const *state) {
  far_jump_observed = state->eax;
  for (;;) {
  }
}
