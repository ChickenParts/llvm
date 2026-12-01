// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=small -std=c23 \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify %s

#include <ia16intrin.h>

extern unsigned char __far_jump_stack_top[] __attribute__((aligned(2)));
extern unsigned char unaligned_stack_top[];
extern unsigned long wrong_width_stack_top[] __attribute__((aligned(2)));
extern unsigned short runtime_segment;

[[clang::ia16_far_jump_entry32(__far_jump_stack_top, 1,
                               IA16_ENTRY_SEGMENT_CS)]] // expected-error@11 {{IA16 far-jump entry data-segment operand must use IA16_ENTRY_SEGMENT_CS}}
[[noreturn]] void literal_data_segment(
    ia16_far_jump_entry32_state_ptr_t state);

[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS, runtime_segment)]] // expected-error {{IA16 far-jump entry stack-segment operand must use IA16_ENTRY_SEGMENT_CS}}
[[noreturn]] void runtime_stack_segment(
    ia16_far_jump_entry32_state_ptr_t state);

[[clang::ia16_far_jump_entry32(unaligned_stack_top, // expected-error {{IA16 far-jump entry stack-top linker declaration must be two-byte aligned}}
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void unaligned_stack(
    ia16_far_jump_entry32_state_ptr_t state);

[[clang::ia16_far_jump_entry32(wrong_width_stack_top, // expected-error {{IA16 far-jump entry stack-top linker declaration must describe an 8-bit object or a 16-bit word address}}
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void wrong_width_stack(
    ia16_far_jump_entry32_state_ptr_t state);

[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void far_jump_entry(ia16_far_jump_entry32_state_ptr_t state);

void call_entry(ia16_far_jump_entry32_state_ptr_t state) {
  far_jump_entry(state); // expected-error {{IA16 far-jump entry function cannot be called as an ordinary C function}}
}

typedef __typeof__(far_jump_entry) far_jump_entry_type;
far_jump_entry_type *far_jump_entry_pointer;
void call_entry_indirect(ia16_far_jump_entry32_state_ptr_t state) {
  far_jump_entry_pointer(state); // expected-error {{IA16 far-jump entry function cannot be called as an ordinary C function}}
}

[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
void missing_noreturn(ia16_far_jump_entry32_state_ptr_t state); // expected-error {{IA16 far-jump entry requires a noreturn void function with one const address-space-2 pointer to a complete 48-byte state record}}

[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void wrong_state(const void *state); // expected-error {{IA16 far-jump entry requires a noreturn void function with one const address-space-2 pointer to a complete 48-byte state record}}

[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void returning_entry(ia16_far_jump_entry32_state_ptr_t state) {
  (void)state;
  return; // expected-error {{IA16 far-jump entry function cannot contain a return statement}}
}
