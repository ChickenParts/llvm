// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -std=c2x -fsyntax-only -verify %s

typedef unsigned int u32;

struct interrupt_frame {
  u32 eip;
  u32 cs;
  u32 eflags;
};

[[gnu::interrupt, clang::x86_interrupt_gprs]]
void handler(struct interrupt_frame *frame) { // expected-error {{'x86_interrupt_gprs' requires a 32-bit x86 target}}
  (void)frame;
}

void no_handler(void) {
  (void)__builtin_x86_interrupt_gprs(); // expected-error {{builtin is only available on a 32-bit x86 target}}
}
