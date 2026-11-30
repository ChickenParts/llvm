// RUN: not %clang --target=i386-unknown-none-elf -std=c23 -ffreestanding \
// RUN:   -fno-pic -fno-pie -mgeneral-regs-only -mstack-alignment=32 \
// RUN:   -S -o /dev/null %s 2>&1 | FileCheck %s

#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void monitor_gate(x86_owned_interrupt32_state_t *state) {
  state->eax = 0;
}

// CHECK: invalid x86-owned-interrupt32 function 'monitor_gate': requires a stack alignment no greater than 16 bytes
