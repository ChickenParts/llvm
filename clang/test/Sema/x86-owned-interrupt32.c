// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s
// expected-no-diagnostics

#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void monitor_gate(x86_owned_interrupt32_state_t *state) {
  state->eax = 0;
}

typedef __typeof__(monitor_gate) monitor_gate_type;
monitor_gate_type *monitor_gate_pointer;
