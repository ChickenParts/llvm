// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -I %S/../../lib/Headers -std=c23 -fwatcom-compat -verify %s
#include <ia16intrin.h>

__attribute__((target("arch=i386,no-x87")))
static void accepted(unsigned short ss, __ia16_u32 esp,
                     const unsigned short __far *words,
                     ia16_realmode_regs32_t __far *regs,
                     __ia16_u32 target) {
  __ia16_farcall32_on_pm_stack(target, ss, esp, words, 3, regs);
}

__attribute__((target("arch=i386,no-x87")))
static void accepted_zero_count(unsigned short ss, __ia16_u32 esp,
                                ia16_realmode_regs32_t __far *regs,
                                __ia16_u32 target) {
  __ia16_farcall32_on_pm_stack(target, ss, esp, 0, 0, regs);
}

__attribute__((target("arch=i386,no-x87")))
static void rejected_null_words(unsigned short ss, __ia16_u32 esp,
                                ia16_realmode_regs32_t __far *regs,
                                __ia16_u32 target) {
  __ia16_farcall32_on_pm_stack(target, ss, esp, 0, 1, regs); // expected-error {{nonzero far procedure argument count requires a non-null word pointer}}
}

__attribute__((target("arch=i386,no-x87")))
static void rejected_dynamic_count(unsigned short ss, __ia16_u32 esp,
                                   const unsigned short __far *words,
                                   unsigned short count,
                                   ia16_realmode_regs32_t __far *regs,
                                   __ia16_u32 target) {
  __ia16_farcall32_on_pm_stack(target, ss, esp, words, count, regs); // expected-error {{far procedure call on a protected-mode stack requires a constant argument count}}
}

__attribute__((target("arch=i386,no-x87")))
static void rejected_oversized_count(unsigned short ss, __ia16_u32 esp,
                                     const unsigned short __far *words,
                                     ia16_realmode_regs32_t __far *regs,
                                     __ia16_u32 target) {
  __ia16_farcall32_on_pm_stack(target, ss, esp, words, 32740, regs); // expected-error {{outside the valid range}}
}
