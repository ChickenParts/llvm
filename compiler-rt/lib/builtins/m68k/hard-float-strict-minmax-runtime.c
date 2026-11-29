//===-- hard-float-strict-minmax-runtime.c - M68k min/max status ----------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#include "hard-float-strict-minmax.h"
extern void __m68k_strict_clear_current(void);
extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_ccsf(uint32_t);
extern void __m68k_strict_ccdf(uint64_t);

static uint32_t minmaxsf(uint32_t a, uint32_t b, uint32_t op) {
  unsigned invalid;
  uint32_t r = (uint32_t)__m68k_strict_minmax_ieee_bits(a, b, 32, op, &invalid);
  if (invalid) {
    uint32_t v = r & ~UINT32_C(0x00400000);
    __m68k_strict_raise_snan((v & UINT32_C(0x80000000)) | UINT32_C(0x7ff00000) |
                                 ((v & UINT32_C(0x007fffff)) >> 3),
                             v << 29);
  } else
    __m68k_strict_clear_current();
  __m68k_strict_ccsf(r);
  return r;
}
static uint64_t minmaxdf(uint32_t ah, uint32_t al, uint32_t bh,
                         uint32_t bl, uint32_t op) {
  uint64_t a = ((uint64_t)ah << 32) | al, b = ((uint64_t)bh << 32) | bl;
  unsigned invalid;
  uint64_t r = __m68k_strict_minmax_ieee_bits(a, b, 64, op, &invalid);
  if (invalid) {
    uint64_t v = r & ~UINT64_C(0x0008000000000000);
    __m68k_strict_raise_snan((uint32_t)(v >> 32), (uint32_t)v);
  } else
    __m68k_strict_clear_current();
  __m68k_strict_ccdf(r);
  return r;
}

uint32_t __m68k_strict_minmaxsf_raw(uint32_t a, uint32_t b, uint32_t max) {
  return minmaxsf(a, b, max != 0);
}
uint64_t __m68k_strict_minmaxdf_raw(uint32_t ah, uint32_t al, uint32_t bh,
                                    uint32_t bl, uint32_t max) {
  return minmaxdf(ah, al, bh, bl, max != 0);
}
uint32_t __m68k_strict_minimumsf_raw(uint32_t a, uint32_t b) {
  return minmaxsf(a, b, 2);
}
uint32_t __m68k_strict_maximumsf_raw(uint32_t a, uint32_t b) {
  return minmaxsf(a, b, 3);
}
uint64_t __m68k_strict_minimumdf_raw(uint32_t ah, uint32_t al, uint32_t bh,
                                     uint32_t bl) {
  return minmaxdf(ah, al, bh, bl, 2);
}
uint64_t __m68k_strict_maximumdf_raw(uint32_t ah, uint32_t al, uint32_t bh,
                                     uint32_t bl) {
  return minmaxdf(ah, al, bh, bl, 3);
}
