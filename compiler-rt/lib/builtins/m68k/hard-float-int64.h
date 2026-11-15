//===-- hard-float-int64.h - M68k integer conversion kernel API --*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_INT64_H
#define COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_INT64_H

#include <stdint.h>

enum {
  M68K_I64_EXACT = 0,
  M68K_I64_INEXACT = 1,
  M68K_I64_INVALID = 2,
  M68K_I64_SNAN = 4
};

uint64_t __m68k_i64_to_fp_bits(uint64_t value, unsigned width, unsigned mode,
                               unsigned is_signed, unsigned *inexact);
uint64_t __m68k_fp_to_i64_bits(uint64_t bits, unsigned width,
                               unsigned is_unsigned, unsigned *flags);

#endif
