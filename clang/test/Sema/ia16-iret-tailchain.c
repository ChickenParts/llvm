// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -fsyntax-only -verify %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;

void outside_interrupt(void) {
  __builtin_ia16_iret_tailchain(0xf0001234UL); // expected-error {{only available in an IA16 interrupt handler}}
}

[[gnu::interrupt]] void ordinary(frame_ptr_t frame) {
  (void)frame;
  __builtin_ia16_iret_tailchain(0xf0001234UL);
}

[[gnu::interrupt, clang::ia16_loadds]] void loadds(frame_ptr_t frame) {
  (void)frame;
  __builtin_ia16_iret_tailchain(0xf0001234UL);
}
