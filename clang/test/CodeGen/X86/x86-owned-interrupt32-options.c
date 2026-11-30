// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -mregparm 2 -emit-llvm -o /dev/null \
// RUN:   -verify=REGPARM %s
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -mregparm 0 -funwind-tables=1 -emit-llvm -o /dev/null \
// RUN:   -verify=UNWIND %s

#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void monitor_gate(x86_owned_interrupt32_state_t *state) {
  state->eax = 0;
}
// REGPARM-error@-3 {{x86 owned interrupt entry does not support -mregparm}}
// UNWIND-error@-4 {{x86 owned interrupt entry requires unwind tables disabled}}
