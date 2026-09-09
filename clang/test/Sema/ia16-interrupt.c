// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -fsyntax-only -verify %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
[[gnu::interrupt]] void good(frame_ptr_t);
[[gnu::interrupt]] int bad_return(frame_ptr_t); // expected-error {{IA16 interrupt handler requires}}
[[gnu::interrupt]] void bad_pointer(frame_t *); // expected-error {{IA16 interrupt handler requires}}
[[gnu::interrupt]] void bad_count(frame_ptr_t, unsigned); // expected-error {{IA16 interrupt handler requires}}
[[gnu::interrupt]] void bad_varargs(frame_ptr_t, ...); // expected-error {{IA16 interrupt handler requires}}
[[gnu::interrupt]] void bad_scalar(int); // expected-error {{IA16 interrupt handler requires}}
void call(frame_ptr_t frame) { good(frame); } // expected-error {{interrupt service routine cannot be called directly}}

void outside(void) {
  __builtin_ia16_interrupt_registers(); // expected-error {{only available in an IA16 interrupt handler}}
}
