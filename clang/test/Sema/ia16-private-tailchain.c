// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -fsyntax-only -verify %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
void ordinary(void) {
  __builtin_ia16_iret_tailchain(0xf0001234UL); // expected-error {{requires an IA16 private-stack interrupt handler}}
}
[[gnu::interrupt]] void nonprivate(frame_ptr_t frame) {
  __builtin_ia16_iret_tailchain(0xf0001234UL); // expected-error {{requires an IA16 private-stack interrupt handler}}
}
