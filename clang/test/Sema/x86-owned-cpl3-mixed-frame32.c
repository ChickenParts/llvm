// RUN: %clang_cc1 -triple i386-none-elf -ffreestanding -std=c23 -verify %s

typedef struct {
  unsigned ss, gs, fs, es, ds, edi, esi, ebp;
  unsigned esp, ebx, edx, ecx, eax, eip, cs, eflags;
} state_t;
extern unsigned char stack_top[], other_stack_top[];
unsigned char defined_top[16];

[[clang::x86_owned_cpl3_mixed_frame32(0x20, 0x28, 0x30, &stack_top)]]
void good(state_t *, unsigned, unsigned);
void good(state_t *s, unsigned present, unsigned error) {}

[[clang::x86_owned_cpl3_mixed_frame32(0x20, 0x28, 0x30, &stack_top)]] // expected-error {{requires a void function with an interrupt state pointer and two unsigned int arguments}}
void missing_arg(state_t *, unsigned);

[[clang::x86_owned_cpl3_mixed_frame32(0x20, 0x28, 0x30, &defined_top)]] // expected-error {{stack-top operand must name an external linker declaration}}
void storage(state_t *, unsigned, unsigned);

[[clang::x86_owned_cpl3_mixed_frame32(0x20, 0x28, 0x30, &stack_top)]]
void conflict(state_t *, unsigned, unsigned);
[[clang::x86_owned_cpl3_mixed_frame32(0x20, 0x28, 0x30, &other_stack_top)]]
void conflict(state_t *, unsigned, unsigned); // expected-error {{redeclaration}}
