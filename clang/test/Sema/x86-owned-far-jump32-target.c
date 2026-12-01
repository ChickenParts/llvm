// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=c23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c23 -ffreestanding -fsyntax-only -verify %s

extern unsigned char far_jump_stack_top[] __attribute__((aligned(16)));
struct far_jump_state;

[[clang::x86_owned_far_jump32(far_jump_stack_top, 32, 40)]] // expected-error {{x86 owned far-jump entry requires a freestanding i386 ELF target}}
[[noreturn]] void far_jump_entry(
    struct far_jump_state const *state);
