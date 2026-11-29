//===-- hard-float-strict-round.h - M68k integral rounding -------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
#ifndef COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_ROUND_H
#define COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_ROUND_H
#include <stdint.h>
enum { M68K_ROUND_EXACT = 0, M68K_ROUND_INEXACT = 1, M68K_ROUND_SNAN = 2 };
enum {
  M68K_ROUND_CEIL = 0,
  M68K_ROUND_FLOOR = 1,
  M68K_ROUND_TRUNC = 2,
  M68K_ROUND_RINT = 3,
  M68K_ROUND_NEARBYINT = 4,
  M68K_ROUND_AWAY = 5,
  M68K_ROUND_EVEN = 6
};
uint64_t __m68k_strict_round_bits(uint64_t bits, unsigned width, unsigned mode,
                                  unsigned operation, unsigned *flags);
#endif
