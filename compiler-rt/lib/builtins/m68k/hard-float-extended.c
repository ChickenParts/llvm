//===-- hard-float-extended.c - Exact binary64 transfer to FP0 -----------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>

/* Construct an exact extended-format operand without touching the FPU. */
void __m68k_fp64_to_extended(uint32_t high, uint32_t low, uint32_t out[3]) {
  uint32_t sign = high & 0x80000000U;
  unsigned exponent = (high >> 20) & 0x7ff;
  uint64_t fraction = ((uint64_t)(high & 0xfffffU) << 32) | low;
  uint64_t significand;
  if (exponent == 0x7ff) {
    exponent = 0x7fff;
    significand = (1ULL << 63) | (fraction << 11);
  } else if (exponent == 0 && !fraction) {
    significand = 0;
  } else {
    int unbiased = exponent ? (int)exponent - 1023 : -1022;
    significand = fraction | (exponent ? 1ULL << 52 : 0);
    while (!(significand & (1ULL << 52))) {
      significand <<= 1;
      --unbiased;
    }
    exponent = (unsigned)(unbiased + 16383);
    significand <<= 11;
  }
  out[0] = sign | (exponent << 16);
  out[1] = (uint32_t)(significand >> 32);
  out[2] = (uint32_t)significand;
}

/* Widen binary32 by bits, including a signaling NaN and its payload. */
void __m68k_fp32_to_extended(uint32_t bits, uint32_t out[3]) {
  uint32_t sign = bits & 0x80000000U;
  unsigned exponent = (bits >> 23) & 0xff;
  uint32_t fraction = bits & 0x7fffffU;
  uint64_t significand;
  if (exponent == 0xff) {
    exponent = 0x7fff;
    significand = (1ULL << 63) | ((uint64_t)fraction << 40);
  } else if (exponent == 0 && !fraction) {
    significand = 0;
  } else {
    int unbiased = exponent ? (int)exponent - 127 : -126;
    significand = fraction | (exponent ? 1U << 23 : 0);
    while (!(significand & (1U << 23))) {
      significand <<= 1;
      --unbiased;
    }
    exponent = (unsigned)(unbiased + 16383);
    significand <<= 40;
  }
  out[0] = sign | (exponent << 16);
  out[1] = (uint32_t)(significand >> 32);
  out[2] = (uint32_t)significand;
}
