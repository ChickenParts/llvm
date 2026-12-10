// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=tiny \
// RUN:   -std=gnu23 -ffreestanding -fsyntax-only -verify %s
#include <ia16intrin.h>

volatile ia16_dispatched_far_control_t cpu;
ia16_dispatched_far_control_t bad_cpu;
extern unsigned short stack_top[];
void word_handler(ia16_dispatched_far_regs16_ptr_t);
void full_handler(ia16_dispatched_far_regs32_ptr_t);

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler)]]
void good(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler, 0x80)]]
void xms_overflow(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler, 0)]]
void zero_overflow(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler, 256)]] // expected-error {{overflow code must fit in one byte}}
void bad_overflow(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler, -1)]] // expected-error {{overflow code must fit in one byte}}
void negative_overflow(void) {}

void bad_call(void) {
  good(); // expected-error {{cannot be called}}
}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 129, word_handler,
                                  full_handler)]] // expected-error@-1 {{stack stride must be even}}
void bad_stride(void) {}

[[clang::ia16_dispatched_far_entry(bad_cpu, stack_top, 512, word_handler,
                                  full_handler)]] // expected-error@-1 {{external volatile two-byte}}
void bad_control(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  word_handler)]] // expected-error {{38-byte full-width}}
void bad_handler(void) {}

[[clang::ia16_dispatched_far_entry(cpu, stack_top, 512, word_handler,
                                  full_handler)]]
void bad_body(void) { (void)0; } // expected-error {{must have an empty body}}

volatile struct {
  unsigned char active_depth, cpu386;
} reversed;

[[clang::ia16_dispatched_far_entry(reversed, stack_top, 512, word_handler,
                                  full_handler)]] // expected-error@-1 {{external volatile two-byte}}
void reversed_control(void) {}
