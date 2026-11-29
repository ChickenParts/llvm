//===-- hard-float-strict-fma.h - M68k strict FMA kernel API ------- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_FMA_H
#define COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_FMA_H

#include <stdint.h>

enum {
  M68K_STRICT_FMA_INEXACT = 1,
  M68K_STRICT_FMA_TINY = 2,
  M68K_STRICT_FMA_OVERFLOW = 4,
  M68K_STRICT_FMA_INVALID = 8,
  M68K_STRICT_FMA_SNAN = 16
};

/* Rounding modes are toward-zero=0, nearest-even=1, upward=2, downward=3,
 * nearest-away=4. */
uint32_t __m68k_strict_fmasf_bits(uint32_t a, uint32_t b, uint32_t c,
                                  unsigned mode, unsigned *flags);
uint64_t __m68k_strict_fmadf_bits(uint32_t ah, uint32_t al, uint32_t bh,
                                  uint32_t bl, uint32_t ch, uint32_t cl,
                                  unsigned mode, unsigned *flags);

uint32_t __m68k_strict_fmasf_raw(uint32_t a, uint32_t b, uint32_t c,
                                 uint32_t mode);
uint64_t __m68k_strict_fmadf_raw(uint32_t ah, uint32_t al, uint32_t bh,
                                 uint32_t bl, uint32_t ch, uint32_t cl,
                                 uint32_t mode);

#endif
