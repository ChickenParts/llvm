// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang --target=i386-pc-msdos -march=i386 -std=c23 \
// RUN:   -ffreestanding -fno-stack-protector -fno-asynchronous-unwind-tables \
// RUN:   -fno-pic -fno-pie -O2 -S -o - %s | FileCheck %s --check-prefix=ASM

#include <x86interruptintrin.h>

extern unsigned char callback_stack_top[] __attribute__((aligned(16)));
extern volatile unsigned int observed_eax;
extern volatile unsigned short observed_es;
extern volatile unsigned int observed_edi;

// IR-LABEL: define dso_local void @protected_callback(
// IR-SAME: #[[ATTR:[0-9]+]]
// ASM-LABEL: protected_callback:
// ASM: pushfl
// ASM-NEXT: cli
// ASM-NEXT: pushal
// ASM: calll .Ltmp
// ASM: popal
// ASM: je .Ltmp
// ASM: sti
// ASM-NEXT: lretl
// ASM: popfl
// ASM-NEXT: lretl
// ASM: movl {{(4\(%esp\)|8\(%ebp\))}}, %eax
// ASM: movl (%eax), %ecx
// ASM: movzwl 34(%eax), %ecx
// ASM: movl 20(%eax), %eax
[[clang::x86_owned_far_entry32(callback_stack_top, 32, 40)]]
void protected_callback(
    x86_owned_far_entry32_state_t const *state) {
  // These volatile writes force real reads from the snapshot. In particular,
  // eax makes the incoming AL available to ordinary C.
  observed_eax = state->eax;
  observed_es = state->es;
  observed_edi = state->edi;
  return;
}

// IR-LABEL: define dso_local void @relative_callback(
// IR-SAME: #[[REL_ATTR:[0-9]+]]
// IR-DAG: attributes #[[ATTR]] = {{.*}}noipa{{.*}}noinline{{.*}}"disable-tail-calls"="true"{{.*}}"x86-owned-far-entry32-data-selector"="32"{{.*}}"x86-owned-far-entry32-stack-selector"="40"{{.*}}"x86-owned-far-entry32-stack-top"="callback_stack_top"
// IR-DAG: attributes #[[REL_ATTR]] = {{.*}}"x86-owned-far-entry32-cs-relative"{{.*}}"x86-owned-far-entry32-data-selector"="8"{{.*}}"x86-owned-far-entry32-stack-selector"="16"
// ASM-LABEL: relative_callback:
// ASM: pushfl
// ASM-NEXT: cli
// ASM-NEXT: pushal
// ASM-NEXT: movl %esp, %ebx
// ASM-NEXT: movw %ds, %ax
// ASM-NEXT: movw %cs, %dx
// ASM-NEXT: addw $8, %dx
// ASM-NEXT: movw %dx, %ds
// ASM: movw %cs, %dx
// ASM-NEXT: addw $8, %dx
// ASM-NEXT: movw %dx, %es
// ASM: movl $callback_stack_top, %edx
// ASM-NEXT: movw %cs, %ax
// ASM-NEXT: addw $16, %ax
// ASM-NEXT: movw %ax, %ss
// ASM-NEXT: movl %edx, %esp
// ASM: lretl
[[clang::x86_owned_far_entry32_cs_relative(callback_stack_top, 8, 16)]]
void relative_callback(x86_owned_far_entry32_state_t const *state) {
  observed_eax = state->eax;
}
