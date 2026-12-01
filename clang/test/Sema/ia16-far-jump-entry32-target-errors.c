// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=medium \
// RUN:   -std=c23 -Werror=unknown-attributes -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small \
// RUN:   -std=c23 -Werror=unknown-attributes -fsyntax-only -verify %s

#include <ia16intrin.h>

extern unsigned char __far_jump_stack_top[] __attribute__((aligned(2)));

[[clang::ia16_far_jump_entry32(__far_jump_stack_top,
                               IA16_ENTRY_SEGMENT_CS,
                               IA16_ENTRY_SEGMENT_CS)]]
[[noreturn]] void far_jump_entry(
    ia16_far_jump_entry32_state_ptr_t state);
// expected-error@13 {{IA16 far-jump entry requires a tiny or small 386+ target}}
