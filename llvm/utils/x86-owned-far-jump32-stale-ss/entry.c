#include <x86interruptintrin.h>

extern unsigned char provider_stack_top[] __attribute__((aligned(16)));
extern void witness_exit(unsigned int status) __attribute__((noreturn));

[[clang::x86_owned_far_jump32(provider_stack_top, 0x10, 0x10)]]
[[noreturn]] void far_jump_entry(x86_owned_far_jump32_state_t const *state) {
  unsigned int ok = state->eax == 0x11112222 &&
                    state->ebx == 0x33334444 &&
                    state->ecx == 0x55556666 &&
                    state->edx == 0x77778888 &&
                    state->esi == 0x9999aaaa &&
                    state->edi == 0xbbbbcccc &&
                    state->ebp == 0xddddeeee &&
                    state->esp == 0x00080000 && state->ds == 0x28 &&
                    state->es == 0x30 && state->fs == 0x38 &&
                    state->gs == 0x40 && state->ss == 0x20 &&
                    state->cs == 0x08 &&
                    (state->eflags & 0x000008d5) == 0x8d5 &&
                    (state->eflags & 0x400) != 0 &&
                    (state->eflags & 0x200) == 0;
  witness_exit(ok ? 0x10 : 0x20);
}
