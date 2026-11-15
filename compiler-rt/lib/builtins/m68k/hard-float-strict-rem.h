//===-- hard-float-strict-rem.h - M68k strict remainder kernel API --*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_REM_H
#define COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_REM_H

#include <stdint.h>

enum {
  M68K_STRICT_REM_EXACT = 0,
  M68K_STRICT_REM_INVALID = 1,
  M68K_STRICT_REM_SNAN = 2
};

/* Width must be 32 or 64. Inputs and the result are IEEE bit patterns. */
uint64_t __m68k_strict_rem_bits(uint64_t a, uint64_t b, unsigned width,
                                unsigned *flags);

uint32_t __m68k_strict_remsf_raw(uint32_t a, uint32_t b);
uint64_t __m68k_strict_remdf_raw(uint32_t ah, uint32_t al, uint32_t bh,
                                 uint32_t bl);

#endif
