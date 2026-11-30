//===-- hard-float-strict-int-round-runtime.c - M68k status bridge --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
#include "hard-float-int64.h"
extern uint64_t __m68k_strict_int_round_bits(uint64_t, unsigned, unsigned,
                                             unsigned, unsigned *);
extern void __m68k_strict_clear_current(void);
extern void __m68k_strict_extsfdf_words(uint32_t, uint32_t[2]);
extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_inexact(void);

static uint64_t convert(uint64_t bits, unsigned width, unsigned output_width,
                        unsigned away, unsigned mode) {
  if (away) {
    mode = 4;
  } else if (mode == 5) {
    uint32_t fpcr;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
    static const unsigned modes[] = {1, 0, 3, 2};
    mode = modes[(fpcr >> 4) & 3];
  }
  unsigned flags;
  uint64_t result =
      __m68k_strict_int_round_bits(bits, width, output_width, mode, &flags);
  if (flags == M68K_I64_SNAN) {
    if (width == 32) {
      uint32_t words[2];
      __m68k_strict_extsfdf_words((uint32_t)bits, words);
    } else {
      __m68k_strict_raise_snan((uint32_t)(bits >> 32), (uint32_t)bits);
    }
  } else if (flags == M68K_I64_INVALID) {
    __m68k_strict_raise_invalid();
  } else if (flags == M68K_I64_INEXACT) {
    __m68k_strict_raise_inexact();
  } else {
    __m68k_strict_clear_current();
  }
  return result;
}

uint32_t __m68k_strict_iroundsfsi_raw(uint32_t bits, uint32_t width,
                                      uint32_t away, uint32_t mode) {
  return (uint32_t)convert(bits, 32, width, away, mode);
}
uint64_t __m68k_strict_iroundsfdi_raw(uint32_t bits, uint32_t width,
                                      uint32_t away, uint32_t mode) {
  return convert(bits, 32, width, away, mode);
}
uint32_t __m68k_strict_irounddfsi_raw(uint32_t high, uint32_t low,
                                      uint32_t width, uint32_t away,
                                      uint32_t mode) {
  return (uint32_t)convert(((uint64_t)high << 32) | low, 64, width, away, mode);
}
uint64_t __m68k_strict_irounddfdi_raw(uint32_t high, uint32_t low,
                                      uint32_t width, uint32_t away,
                                      uint32_t mode) {
  return convert(((uint64_t)high << 32) | low, 64, width, away, mode);
}
