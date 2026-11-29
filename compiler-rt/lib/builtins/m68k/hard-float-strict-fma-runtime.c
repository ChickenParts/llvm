//===-- hard-float-strict-fma-runtime.c - M68k strict FMA bridge ---------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hard-float-strict-fma.h"

extern void __m68k_strict_clear_current(void);
extern void __m68k_strict_extsfdf_words(uint32_t, uint32_t[2]);
extern void __m68k_strict_raise_invalid(void);
extern void __m68k_strict_raise_inexact(void);
extern void __m68k_strict_raise_tiny_exact(void);
extern void __m68k_strict_raise_tiny_inexact(void);
extern void __m68k_strict_raise_overflow(void);
extern void __m68k_strict_raise_snan(uint32_t, uint32_t);
extern void __m68k_strict_ccsf(uint32_t);
extern void __m68k_strict_ccdf(uint64_t);

uint32_t __m68k_strict_fmasf_raw(uint32_t A, uint32_t B, uint32_t C,
                                 uint32_t Mode) {
  if (Mode == 5) {
    uint32_t FPCR;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(FPCR) : : "memory");
    static const unsigned Modes[] = {1, 0, 3, 2};
    Mode = Modes[(FPCR >> 4) & 3];
  }

  unsigned Flags;
  uint32_t Result = __m68k_strict_fmasf_bits(A, B, C, Mode, &Flags);
  if (Flags & M68K_STRICT_FMA_SNAN) {
    uint32_t Words[2];
    __m68k_strict_extsfdf_words(Result & ~UINT32_C(0x00400000), Words);
  } else if (Flags & M68K_STRICT_FMA_INVALID) {
    __m68k_strict_raise_invalid();
  } else if (Flags & M68K_STRICT_FMA_OVERFLOW) {
    __m68k_strict_raise_overflow();
  } else if (Flags & M68K_STRICT_FMA_TINY) {
    if (Flags & M68K_STRICT_FMA_INEXACT)
      __m68k_strict_raise_tiny_inexact();
    else
      __m68k_strict_raise_tiny_exact();
  } else if (Flags & M68K_STRICT_FMA_INEXACT) {
    __m68k_strict_raise_inexact();
  } else {
    __m68k_strict_clear_current();
  }
  __m68k_strict_ccsf(Result);
  return Result;
}

uint64_t __m68k_strict_fmadf_raw(uint32_t Ah, uint32_t Al, uint32_t Bh,
                                 uint32_t Bl, uint32_t Ch, uint32_t Cl,
                                 uint32_t Mode) {
  if (Mode == 5) {
    uint32_t FPCR;
    __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(FPCR) : : "memory");
    static const unsigned Modes[] = {1, 0, 3, 2};
    Mode = Modes[(FPCR >> 4) & 3];
  }

  unsigned Flags;
  uint64_t Result =
      __m68k_strict_fmadf_bits(Ah, Al, Bh, Bl, Ch, Cl, Mode, &Flags);
  if (Flags & M68K_STRICT_FMA_SNAN) {
    uint64_t Signaling = Result & ~UINT64_C(0x0008000000000000);
    __m68k_strict_raise_snan((uint32_t)(Signaling >> 32),
                             (uint32_t)Signaling);
  } else if (Flags & M68K_STRICT_FMA_INVALID) {
    __m68k_strict_raise_invalid();
  } else if (Flags & M68K_STRICT_FMA_OVERFLOW) {
    __m68k_strict_raise_overflow();
  } else if (Flags & M68K_STRICT_FMA_TINY) {
    if (Flags & M68K_STRICT_FMA_INEXACT)
      __m68k_strict_raise_tiny_inexact();
    else
      __m68k_strict_raise_tiny_exact();
  } else if (Flags & M68K_STRICT_FMA_INEXACT) {
    __m68k_strict_raise_inexact();
  } else {
    __m68k_strict_clear_current();
  }
  __m68k_strict_ccdf(Result);
  return Result;
}
