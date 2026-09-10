// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -fsyntax-only -verify %s

#include <ia16intrin.h>

// The packet-driver entry is a far CALL/RETF callback.  Its incoming register
// image is compiler-owned and writable through the existing intrinsic.
[[clang::ia16_far, clang::ia16_saveregs]]
void callback(void) {
  ia16_interrupt_registers()->es = 0x1234;
  ia16_interrupt_registers()->di = 0x5678;
}

// The callback type propagates through typeof, but neither direct nor
// indirect ordinary C calls may use the foreign-entry-only convention.
void direct_callback_call(void) {
  callback(); // expected-error {{IA16 far saved-register callback may only be entered by a foreign far CALL}}
}
__typeof__(callback) *callback_pointer = callback;
void indirect_callback_call(void) {
  callback_pointer(); // expected-error {{IA16 far saved-register callback may only be entered by a foreign far CALL}}
}
void (*ordinary_pointer)(void) = callback; // expected-error {{changes address space of pointer}}
typedef void ordinary_far_function(void) __attribute__((address_space(6)));
ordinary_far_function *ordinary_far_pointer = callback; // expected-error {{incompatible function pointer types}}
void cast_callback_types(void) {
  ordinary_far_function *ordinary_far_cast =
      (ordinary_far_function *)callback_pointer; // expected-error {{IA16 far saved-register callback may only be entered by a foreign far CALL}}
  __typeof__(callback) *callback_cast =
      (__typeof__(callback) *)ordinary_far_pointer; // expected-error {{IA16 far saved-register callback may only be entered by a foreign far CALL}}
  (void)ordinary_far_cast;
  (void)callback_cast;
}

// Attributes on a prototype are inherited by an unannotated definition.
[[clang::ia16_far, clang::ia16_saveregs]] void declared_callback(void);
void declared_callback(void) {}

[[clang::ia16_far]] void ordinary_far(void) {
  __builtin_ia16_interrupt_registers(); // expected-error {{only available in an IA16 interrupt handler}}
}

typedef struct { unsigned short ip, cs, flags; } interrupt_frame_t;
typedef interrupt_frame_t __attribute__((address_space(2))) *interrupt_frame_ptr_t;
[[gnu::interrupt, clang::ia16_saveregs]]
void redundant_saved_registers(interrupt_frame_ptr_t);

[[clang::ia16_saveregs]] void save_without_far(void); // expected-error {{ia16_saveregs requires ia16_far}}
[[clang::ia16_loadds]] void loadds_without_handler(void); // expected-error {{ia16_loadds requires an IA16 interrupt handler or saved-register far callback}}
[[clang::ia16_far, clang::ia16_saveregs]] int callback_return(void); // expected-error {{IA16 far callback requires a void return type and no parameters or variadic arguments}}
[[clang::ia16_far, clang::ia16_saveregs]] void callback_parameter(unsigned short); // expected-error {{IA16 far callback requires a void return type and no parameters or variadic arguments}}
[[clang::ia16_far, clang::ia16_saveregs]] void callback_variadic(int, ...); // expected-error {{IA16 far callback requires a void return type and no parameters or variadic arguments}}
