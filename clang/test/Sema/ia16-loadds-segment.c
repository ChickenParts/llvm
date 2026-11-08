// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -fsyntax-only -verify %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
extern unsigned short data_segment[], other_segment[];
extern unsigned short bottom[], top[], scratch[6];
unsigned short defined;
[[gnu::interrupt, clang::ia16_loadds(data_segment)]] void irq(frame_ptr_t);
[[gnu::interrupt, clang::ia16_loadds(data_segment)]] void irq(frame_ptr_t);
[[gnu::interrupt, clang::ia16_loadds(other_segment)]] void irq(frame_ptr_t); // expected-error {{different segment}}
[[gnu::interrupt, clang::ia16_loadds(defined)]] void bad(frame_ptr_t); // expected-error {{external linker declaration}}
[[gnu::interrupt, clang::ia16_loadds]] void legacy(frame_ptr_t);
[[gnu::interrupt, clang::ia16_loadds(data_segment)]] void legacy(frame_ptr_t); // expected-error {{different segment}}
[[gnu::interrupt, clang::ia16_loadds(data_segment),
  clang::ia16_private_stack(bottom, top, scratch, data_segment)]] void same_segment(frame_ptr_t);
[[gnu::interrupt, clang::ia16_loadds(data_segment),
  clang::ia16_private_stack(bottom, top, scratch, other_segment)]] void mismatch(frame_ptr_t); // expected-error {{private stack and data segment must match}}
