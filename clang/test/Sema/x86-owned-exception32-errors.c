// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -ffreestanding \
// RUN:   -Wno-incompatible-function-pointer-types -fsyntax-only -verify %s

#include <x86interruptintrin.h>

extern unsigned char exception_stack_top[] __attribute__((aligned(16)));
extern unsigned char unaligned_stack_top[];

[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
void wrong_state(x86_owned_interrupt32_state_t *state, unsigned int error_code);
// expected-error@-2 {{x86 owned exception entry requires a void function with a pointer to a complete 64-byte register state and an unsigned int error code}}

[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
void signed_error_code(x86_owned_exception32_state_t *state, int error_code);
// expected-error@-2 {{x86 owned exception entry requires a void function with a pointer to a complete 64-byte register state and an unsigned int error code}}

[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
int nonvoid_entry(x86_owned_exception32_state_t *state,
                  unsigned int error_code);
// expected-error@-3 {{x86 owned exception entry requires a void function with a pointer to a complete 64-byte register state and an unsigned int error code}}

[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
void missing_error_code(x86_owned_exception32_state_t *state);
// expected-error@-2 {{x86 owned exception entry requires a void function with a pointer to a complete 64-byte register state and an unsigned int error code}}

[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
void variadic_entry(x86_owned_exception32_state_t *state,
                    unsigned int error_code, ...);
// expected-error@-3 {{x86 owned exception entry requires a void function with a pointer to a complete 64-byte register state and an unsigned int error code}}

[[clang::x86_owned_exception32(unaligned_stack_top, 32, 40)]]
void unaligned_stack(x86_owned_exception32_state_t *state,
                     unsigned int error_code);
// expected-error@-3 {{x86 owned exception entry stack-top linker declaration must be 16-byte aligned}}

[[clang::x86_owned_exception32(exception_stack_top, 0, 40)]]
void null_data_selector(x86_owned_exception32_state_t *state,
                        unsigned int error_code);
// expected-error@-3 {{x86 owned exception entry data selector must be a nonzero 16-bit ring-0 GDT selector constant}}

[[clang::x86_owned_exception32(exception_stack_top, 32, 40)]]
void mismatched_redeclaration(x86_owned_exception32_state_t *state,
                              unsigned int error_code);
[[clang::x86_owned_exception32(exception_stack_top, 32, 48)]]
void mismatched_redeclaration(x86_owned_exception32_state_t *state,
                              unsigned int error_code);
// expected-error@-2 {{x86 owned exception entry redeclaration does not match its previous entry declaration}}

