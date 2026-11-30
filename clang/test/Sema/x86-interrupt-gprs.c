// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-feature -x87 -target-feature -mmx -target-feature -sse -std=c2x -fsyntax-only -verify %s

typedef unsigned int u32;

struct interrupt_frame {
  u32 eip;
  u32 cs;
  u32 eflags;
};

[[gnu::interrupt, clang::x86_interrupt_gprs]]
void handler(struct interrupt_frame *frame) {
  u32 *gprs = (u32 *)__builtin_x86_interrupt_gprs();
  gprs[7] = gprs[0];
  frame->eflags &= ~1u;
}

void no_handler(void) {
  (void)__builtin_x86_interrupt_gprs(); // expected-error {{builtin is only available in an x86_interrupt_gprs handler}}
}

[[gnu::interrupt, clang::x86_interrupt_gprs]]
void error_code_handler(struct interrupt_frame *frame, u32 error) { // expected-error {{'x86_interrupt_gprs' requires a non-naked, single-parameter x86 interrupt handler}}
  (void)frame;
  (void)error;
}

[[gnu::interrupt, clang::x86_interrupt_gprs]] __attribute__((naked))
void naked_handler(struct interrupt_frame *frame); // expected-error {{'x86_interrupt_gprs' requires a non-naked, single-parameter x86 interrupt handler}}

[[clang::x86_interrupt_gprs]]
void missing_interrupt(struct interrupt_frame *frame) { // expected-error {{'x86_interrupt_gprs' requires a non-naked, single-parameter x86 interrupt handler}}
  (void)frame;
}
