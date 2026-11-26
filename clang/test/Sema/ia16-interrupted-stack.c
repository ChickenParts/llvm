// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -std=gnu23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu23 -fsyntax-only -verify=other %s

#ifdef __IA16__
typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
extern unsigned short bottom[], top[], scratch[6];
void ordinary(void) {
  __builtin_ia16_interrupted_stack(); // expected-error {{requires an IA16 private-stack interrupt handler}}
}
[[gnu::interrupt]] void nonprivate(frame_ptr_t frame) {
  __builtin_ia16_interrupted_stack(); // expected-error {{requires an IA16 private-stack interrupt handler}}
}
[[gnu::interrupt, clang::ia16_private_stack(bottom, top, scratch)]]
void private_handler(frame_ptr_t frame) {
  unsigned long snapshot = __builtin_ia16_interrupted_stack();
  (void)snapshot;
}
[[clang::ia16_far, clang::ia16_saveregs,
  clang::ia16_private_stack(bottom, top, scratch)]]
void callback(void) {
  __builtin_ia16_interrupted_stack(); // expected-error {{requires an IA16 private-stack interrupt handler}}
}
#else
void other_target(void) {
  __builtin_ia16_interrupted_stack(); // other-error {{builtin is not supported on this target}}
}
#endif
