//===-- hard-float-strict-rem-runtime.c - M68k remainder status wrappers --===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hard-float-strict-rem.h"

extern void __m68k_strict_clear_current(void);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_ccsf(uint32_t);
extern void __m68k_strict_ccdf(uint64_t);

static void update_status(uint64_t result, unsigned width, unsigned flags) {
  if (flags == M68K_STRICT_REM_SNAN) {
    if (width == 32) {
      /* Rebuild the input sNaN, then widen its payload to binary64 by bits. */
      uint32_t value = (uint32_t)result & ~UINT32_C(0x00400000);
      __m68k_strict_raise_snan((value & UINT32_C(0x80000000)) |
                                   UINT32_C(0x7ff00000) |
                                   ((value & UINT32_C(0x007fffff)) >> 3),
                               value << 29);
    } else {
      uint64_t signaling = result & ~UINT64_C(0x0008000000000000);
      __m68k_strict_raise_snan((uint32_t)(signaling >> 32),
                               (uint32_t)signaling);
    }
  } else if (flags == M68K_STRICT_REM_INVALID) {
    __m68k_strict_raise_invalid();
  } else {
    __m68k_strict_clear_current();
  }
}

uint32_t __m68k_strict_remsf_raw(uint32_t a, uint32_t b) {
  unsigned flags;
  uint32_t result = (uint32_t)__m68k_strict_rem_bits(a, b, 32, &flags);
  update_status(result, 32, flags);
  __m68k_strict_ccsf(result);
  return result;
}

uint64_t __m68k_strict_remdf_raw(uint32_t ah, uint32_t al, uint32_t bh,
                                 uint32_t bl) {
  uint64_t a = ((uint64_t)ah << 32) | al;
  uint64_t b = ((uint64_t)bh << 32) | bl;
  unsigned flags;
  uint64_t result = __m68k_strict_rem_bits(a, b, 64, &flags);
  update_status(result, 64, flags);
  __m68k_strict_ccdf(result);
  return result;
}
