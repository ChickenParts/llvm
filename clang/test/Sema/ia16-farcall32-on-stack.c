// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -I %S/../../lib/Headers -std=c23 -fwatcom-compat -verify %s
#include <ia16intrin.h>

__attribute__((target("arch=i386,no-x87")))
static void accepted(unsigned short ss, unsigned short sp,
                     const unsigned short __far *words, unsigned short count,
                     ia16_realmode_regs32_t __far *regs, __ia16_u32 target) {
  __ia16_farcall32_on_stack(target, ss, sp, words, count, regs);
}

__attribute__((target("arch=i386,no-x87")))
static void accepted_zero_count(unsigned short ss, unsigned short sp,
                                ia16_realmode_regs32_t __far *regs,
                                __ia16_u32 target) {
  __ia16_farcall32_on_stack(target, ss, sp, 0, 0, regs);
}

__attribute__((target("arch=i386,no-x87")))
static void accepted_maximum_count(unsigned short ss, unsigned short sp,
                                   const unsigned short __far *words,
                                   ia16_realmode_regs32_t __far *regs,
                                   __ia16_u32 target) {
  __ia16_farcall32_on_stack(target, ss, sp, words, 32745, regs);
}

__attribute__((target("arch=i386,no-x87")))
static void rejected_oversized_count(unsigned short ss, unsigned short sp,
                                     const unsigned short __far *words,
                                     ia16_realmode_regs32_t __far *regs,
                                     __ia16_u32 target) {
  __ia16_farcall32_on_stack(target, ss, sp, words, 32746, regs); // expected-error {{outside the valid range}}
}

__attribute__((target("arch=8086,no-x87")))
static void rejected_cpu(unsigned short ss, unsigned short sp,
                         const unsigned short __far *words,
                         unsigned short count,
                         ia16_realmode_regs32_t __far *regs,
                         __ia16_u32 target) {
  __ia16_farcall32_on_stack(target, ss, sp, words, count, regs); // expected-error {{full-width IA16 far procedure call requires a function target of 80386 or later}}
}
