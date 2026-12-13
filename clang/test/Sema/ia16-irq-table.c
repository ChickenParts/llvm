// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=tiny -ffreestanding -std=c23 -fsyntax-only -verify %s

struct regs { unsigned short words[9]; };
struct words3 { unsigned short a, b, c; };
struct words9 { unsigned short a, b, c, d, e, f, g, h, i; };
typedef struct words3 __attribute__((address_space(2))) *frame;
typedef struct words9 __attribute__((address_space(2))) *saved;
void handle(unsigned slot, saved r, frame f);
void wrong(unsigned slot, struct regs *r, frame f);

[[clang::ia16_irq_table(16, handle)]] void valid(void) {}
[[clang::ia16_irq_table(0, handle)]] void zero(void) {} // expected-error {{count must be in}}
[[clang::ia16_irq_table(257, handle)]] void large(void) {} // expected-error {{count must be in}}
[[clang::ia16_irq_table(3, wrong)]] void bad(void) {} // expected-error {{requires a near C handler}}
[[clang::ia16_irq_table(1, handle)]] void body(void) { // expected-error {{must have an empty body}}
  return;
}
