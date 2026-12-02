// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s
#include <x86interruptintrin.h>

extern unsigned char monitor_stack_top[] __attribute__((aligned(16)));

[[clang::x86_owned_interrupt32_resume_flag,
  clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void resume_gate(x86_owned_interrupt32_state_t *state);

[[clang::x86_owned_interrupt32(monitor_stack_top, 32, 40)]]
void default_gate(x86_owned_interrupt32_state_t *state);

[[clang::x86_owned_interrupt32_resume_flag]]
void missing_owned_entry(x86_owned_interrupt32_state_t *state);
// expected-error@-1 {{x86 owned interrupt resume-flag opt-in requires a no-error SS.B=1 x86_owned_interrupt32 entry}}

[[clang::x86_owned_interrupt32_resume_flag,
  clang::x86_owned_interrupt32_table(monitor_stack_top, 32, 40)]]
void vector_table(x86_owned_interrupt32_state_t *state, unsigned vector);
// expected-error@-1 {{x86 owned interrupt resume-flag opt-in requires a no-error SS.B=1 x86_owned_interrupt32 entry}}

[[clang::x86_owned_interrupt32_resume_flag,
  clang::x86_owned_interrupt32_stack16(monitor_stack_top, 32, 40)]]
void stack16_gate(x86_owned_interrupt32_state_t *state);
// expected-error@-1 {{x86 owned interrupt resume-flag opt-in requires a no-error SS.B=1 x86_owned_interrupt32 entry}}

[[clang::x86_owned_exception32(monitor_stack_top, 32, 40),
  clang::x86_owned_interrupt32_resume_flag]]
void exception_gate(x86_owned_exception32_state_t *state, unsigned error);
// expected-error@-1 {{x86 owned interrupt resume-flag opt-in requires a no-error SS.B=1 x86_owned_interrupt32 entry}}

[[clang::x86_owned_cpl3_interrupt32(32, 40),
  clang::x86_owned_interrupt32_resume_flag]]
void cpl3_gate(x86_owned_cpl3_interrupt32_state_t *state);
// expected-error@-1 {{x86 owned interrupt resume-flag opt-in requires a no-error SS.B=1 x86_owned_interrupt32 entry}}
