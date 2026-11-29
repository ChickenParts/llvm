//===-- hard-float-strict-round-runtime.c - M68k status bridge ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
#include "hard-float-strict-round.h"
extern void __m68k_strict_clear_current(void);
extern void __m68k_strict_extsfdf_words(uint32_t, uint32_t[2]);
extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_ccsf(uint32_t);
extern void __m68k_strict_ccdf(uint64_t);

static unsigned resolve_mode(unsigned mode) {
  if (mode != 5)
    return mode;
  uint32_t fpcr;
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(fpcr) : : "memory");
  static const unsigned modes[] = {1, 0, 3, 2};
  return modes[(fpcr >> 4) & 3];
}

uint32_t __m68k_strict_roundsf_raw(uint32_t bits, uint32_t operation,
                                   uint32_t mode) {
  unsigned flags;
  uint32_t result = (uint32_t)__m68k_strict_round_bits(
      bits, 32, resolve_mode(mode), operation, &flags);
  if (flags == M68K_ROUND_SNAN) {
    uint32_t words[2];
    __m68k_strict_extsfdf_words(bits, words);
  } else if (flags == M68K_ROUND_INEXACT)
    __m68k_strict_raise_inexact();
  else
    __m68k_strict_clear_current();
  __m68k_strict_ccsf(result);
  return result;
}

uint64_t __m68k_strict_rounddf_raw(uint32_t high, uint32_t low,
                                   uint32_t operation, uint32_t mode) {
  unsigned flags;
  uint64_t bits = ((uint64_t)high << 32) | low;
  uint64_t result =
      __m68k_strict_round_bits(bits, 64, resolve_mode(mode), operation, &flags);
  if (flags == M68K_ROUND_SNAN)
    __m68k_strict_raise_snan(high, low);
  else if (flags == M68K_ROUND_INEXACT)
    __m68k_strict_raise_inexact();
  else
    __m68k_strict_clear_current();
  __m68k_strict_ccdf(result);
  return result;
}
