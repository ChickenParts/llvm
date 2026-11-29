//===-- hard-float-strict-minmax.h - M68k minNum/maxNum ---------*- C -*-===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#ifndef COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_MINMAX_H
#define COMPILER_RT_LIB_BUILTINS_M68K_HARD_FLOAT_STRICT_MINMAX_H
#include <stdint.h>
uint64_t __m68k_strict_minmax_bits(uint64_t, uint64_t, unsigned, unsigned,
                                   unsigned *);
uint64_t __m68k_strict_minmax_ieee_bits(uint64_t, uint64_t, unsigned, unsigned,
                                        unsigned *);
#endif
