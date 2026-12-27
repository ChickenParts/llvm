// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 \
// RUN:   -mmemory-model=small -std=c23 -O2 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny \
// RUN:   -std=c23 -ffreestanding -fno-stack-protector \
// RUN:   -fno-asynchronous-unwind-tables -O2 -mllvm -verify-machineinstrs \
// RUN:   -S -o - %s | FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

extern unsigned char __transparent_entry_stack_top[]
    __attribute__((aligned(2)));
extern volatile unsigned long transparent_eax;
extern volatile unsigned short transparent_es;
extern volatile unsigned short transparent_flags;

// IR-LABEL: define dso_local void @transparent_entry(
// IR-SAME: #[[ATTR:[0-9]+]]
// IR-DAG: attributes #[[ATTR]] = {{.*}}"ia16-far-entry32-stack-top"="__transparent_entry_stack_top"{{.*}}"ia16-far-entry32-transparent"
// ASM-LABEL: transparent_entry:
// ASM: movw 4(%bp), %bx
// ASM: movl %ss:(%bx), %eax
// ASM-NEXT: movl %eax, transparent_eax
// ASM: movw %ss:34(%bx), %ax
// ASM: movw %ss:50(%bx), %ax
// ASM-NOT: orw $1, %ax
// ASM: lretw
[[clang::ia16_far_entry32_transparent(__transparent_entry_stack_top)]]
void transparent_entry(ia16_far_entry32_state_ptr_t state) {
  transparent_eax = state->eax;
  transparent_es = state->es;
  transparent_flags = state->flags;
  return;
}
