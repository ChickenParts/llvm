//===-- hard-float-strict-int-round.c - strict integer rounding
//------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
#include "hard-float-int64.h"
#include "hard-float-strict-round.h"

// Return a signed integer bit pattern; flags are M68K_I64_* values.  On an
// invalid result the integer value is unspecified. Round before testing the
// target width, since rounding itself can cross the representable boundary.
uint64_t __m68k_strict_int_round_bits(uint64_t bits, unsigned input_width,
                                      unsigned output_width, unsigned mode,
                                      unsigned *flags) {
  unsigned round_flags, convert_flags;
  uint64_t rounded = __m68k_strict_round_bits(bits, input_width, mode,
                                              M68K_ROUND_RINT, &round_flags);
  if (round_flags == M68K_ROUND_SNAN) {
    *flags = M68K_I64_SNAN;
    return 0;
  }
  uint64_t result =
      __m68k_fp_to_i64_bits(rounded, input_width, 0, &convert_flags);
  if (convert_flags == M68K_I64_INVALID ||
      (output_width == 32 &&
       (result >> 32) !=
           ((result & UINT64_C(0x80000000)) ? UINT64_C(0xffffffff) : 0))) {
    *flags = M68K_I64_INVALID;
    return 0;
  }
  *flags =
      round_flags == M68K_ROUND_INEXACT ? M68K_I64_INEXACT : M68K_I64_EXACT;
  return result;
}
