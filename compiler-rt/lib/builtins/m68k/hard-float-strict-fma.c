//===-- hard-float-strict-fma.c - M68k integer binary32 FMA --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hard-float-strict-fma.h"

#define FMA_SIGN UINT32_C(0x80000000)
#define FMA_EXP UINT32_C(0x7f800000)
#define FMA_FRAC UINT32_C(0x007fffff)
#define FMA_QUIET UINT32_C(0x00400000)
#define FMA_CANONICAL_NAN UINT32_C(0x7fc00000)
/* The largest alignment span is 402 bits between the minimum product scale
 * and maximum addend scale, plus a 24-bit significand. */
#define FMA_LIMBS 8

typedef struct {
  uint64_t Limb[FMA_LIMBS];
} BigMagnitude;

/* Keep these copies explicit so the builtins archive never calls libc. */
static void clear(BigMagnitude *Value) {
  volatile uint64_t *Limb = Value->Limb;
  for (unsigned I = 0; I < FMA_LIMBS; ++I)
    Limb[I] = 0;
}

static void copy(BigMagnitude *Destination, const BigMagnitude *Source) {
  volatile uint64_t *Out = Destination->Limb;
  const volatile uint64_t *In = Source->Limb;
  for (unsigned I = 0; I < FMA_LIMBS; ++I)
    Out[I] = In[I];
}

static int is_nan(uint32_t Bits) {
  return (Bits & FMA_EXP) == FMA_EXP && (Bits & FMA_FRAC) != 0;
}

static int is_snan(uint32_t Bits) {
  return is_nan(Bits) && !(Bits & FMA_QUIET);
}

static int is_inf(uint32_t Bits) { return (Bits & ~FMA_SIGN) == FMA_EXP; }

static int is_zero(uint32_t Bits) { return (Bits & ~FMA_SIGN) == 0; }

static uint32_t decode_significand(uint32_t Bits, int *Scale) {
  unsigned Exponent = (Bits & FMA_EXP) >> 23;
  uint32_t Fraction = Bits & FMA_FRAC;
  if (!Exponent) {
    *Scale = -149;
    return Fraction;
  }
  *Scale = (int)Exponent - 150;
  return UINT32_C(0x00800000) | Fraction;
}

/* The 24-bit inputs split into 16-bit partial products, avoiding a 64-bit
 * multiplication helper in the runtime archive. */
static uint64_t multiply_significands(uint32_t A, uint32_t B) {
  uint32_t A0 = A & UINT32_C(0xffff), A1 = A >> 16;
  uint32_t B0 = B & UINT32_C(0xffff), B1 = B >> 16;
  uint32_t P00 = A0 * B0;
  uint32_t P01 = A0 * B1;
  uint32_t P10 = A1 * B0;
  uint32_t P11 = A1 * B1;
  return (uint64_t)P00 + ((uint64_t)P01 << 16) + ((uint64_t)P10 << 16) +
         ((uint64_t)P11 << 32);
}

static void set_bit(BigMagnitude *Value, unsigned Position) {
  Value->Limb[Position / 64] |= UINT64_C(1) << (Position % 64);
}

static void set_shifted(BigMagnitude *Value, uint64_t Bits, unsigned Shift) {
  for (unsigned I = 0; Bits; ++I, Bits >>= 1)
    if (Bits & 1)
      set_bit(Value, Shift + I);
}

static unsigned bit_length(const BigMagnitude *Value) {
  for (unsigned I = FMA_LIMBS; I != 0; --I) {
    uint64_t Word = Value->Limb[I - 1];
    if (Word) {
      unsigned Length = 1;
      while (Word >>= 1)
        ++Length;
      return (I - 1) * 64 + Length;
    }
  }
  return 0;
}

static unsigned bit_at(const BigMagnitude *Value, unsigned Position) {
  if (Position >= FMA_LIMBS * 64)
    return 0;
  return (unsigned)((Value->Limb[Position / 64] >> (Position % 64)) & 1);
}

/* Return whether any of the low Count bits are set. */
static int any_below(const BigMagnitude *Value, unsigned Count) {
  unsigned FullWords = Count / 64;
  unsigned Remaining = Count % 64;
  if (FullWords > FMA_LIMBS)
    FullWords = FMA_LIMBS;
  for (unsigned I = 0; I < FullWords; ++I)
    if (Value->Limb[I])
      return 1;
  if (Remaining && FullWords < FMA_LIMBS) {
    uint64_t Mask = (UINT64_C(1) << Remaining) - 1;
    if (Value->Limb[FullWords] & Mask)
      return 1;
  }
  return 0;
}

static uint32_t extract_shifted(const BigMagnitude *Value, unsigned Shift) {
  uint32_t Result = 0;
  for (unsigned I = 0; I < 25; ++I)
    if (bit_at(Value, Shift + I))
      Result |= UINT32_C(1) << I;
  return Result;
}

static int compare(const BigMagnitude *A, const BigMagnitude *B) {
  for (unsigned I = FMA_LIMBS; I != 0; --I) {
    if (A->Limb[I - 1] < B->Limb[I - 1])
      return -1;
    if (A->Limb[I - 1] > B->Limb[I - 1])
      return 1;
  }
  return 0;
}

static void add(BigMagnitude *A, const BigMagnitude *B) {
  uint64_t Carry = 0;
  for (unsigned I = 0; I < FMA_LIMBS; ++I) {
    uint64_t First = A->Limb[I] + B->Limb[I];
    uint64_t CarryFirst = First < A->Limb[I];
    uint64_t Second = First + Carry;
    uint64_t CarrySecond = Second < First;
    A->Limb[I] = Second;
    Carry = CarryFirst | CarrySecond;
  }
}

/* A must be greater than or equal to B. */
static void subtract(BigMagnitude *A, const BigMagnitude *B) {
  uint64_t Borrow = 0;
  for (unsigned I = 0; I < FMA_LIMBS; ++I) {
    uint64_t First = A->Limb[I] - B->Limb[I];
    uint64_t BorrowFirst = A->Limb[I] < B->Limb[I];
    uint64_t Second = First - Borrow;
    uint64_t BorrowSecond = First < Borrow;
    A->Limb[I] = Second;
    Borrow = BorrowFirst | BorrowSecond;
  }
}

static int should_increment(unsigned Mode, int Sign, uint32_t Quotient,
                            unsigned Guard, int Sticky) {
  switch (Mode) {
  case 0: // toward zero
    return 0;
  case 1: // nearest, ties to even
    return Guard && (Sticky || (Quotient & 1));
  case 2: // toward positive
    return !Sign && (Guard || Sticky);
  case 3: // toward negative
    return Sign && (Guard || Sticky);
  case 4: // nearest, ties away
    return Guard;
  default:
    return 0;
  }
}

static int overflow_to_infinity(unsigned Mode, int Sign) {
  return Mode == 1 || Mode == 4 || (Mode == 2 && !Sign) || (Mode == 3 && Sign);
}

static uint32_t round_finite(const BigMagnitude *Magnitude, int Scale,
                             unsigned Mode, int Sign, unsigned *Flags) {
  unsigned Length = bit_length(Magnitude);
  int Exponent = Scale + (int)Length - 1;
  int Tiny = Exponent < -126;
  int TargetScale = Tiny ? -149 : Exponent - 23;
  int Shift = TargetScale - Scale;
  uint32_t Quotient;
  unsigned Guard = 0;
  int Sticky = 0;

  if (Shift > 0) {
    Quotient = extract_shifted(Magnitude, (unsigned)Shift);
    Guard = bit_at(Magnitude, (unsigned)Shift - 1);
    Sticky = any_below(Magnitude, (unsigned)Shift - 1);
  } else {
    /* The exact value has fewer than 24 significant bits here. */
    Quotient = (uint32_t)(Magnitude->Limb[0] << (unsigned)-Shift);
  }

  *Flags = Tiny ? M68K_STRICT_FMA_TINY : 0;
  if (Guard || Sticky)
    *Flags |= M68K_STRICT_FMA_INEXACT;
  if (should_increment(Mode, Sign, Quotient, Guard, Sticky))
    ++Quotient;

  if (Tiny) {
    uint32_t ExponentField = Quotient >= UINT32_C(0x00800000) ? 1 : 0;
    uint32_t Fraction =
        ExponentField ? Quotient - UINT32_C(0x00800000) : Quotient;
    return (Sign ? FMA_SIGN : 0) | (ExponentField << 23) | Fraction;
  }

  if (Quotient >= UINT32_C(0x01000000)) {
    Quotient >>= 1;
    ++Exponent;
  }
  if (Exponent > 127) {
    *Flags = M68K_STRICT_FMA_OVERFLOW | M68K_STRICT_FMA_INEXACT;
    uint32_t Result =
        overflow_to_infinity(Mode, Sign) ? FMA_EXP : UINT32_C(0x7f7fffff);
    return (Sign ? FMA_SIGN : 0) | Result;
  }

  return (Sign ? FMA_SIGN : 0) | ((uint32_t)(Exponent + 127) << 23) |
         (Quotient & FMA_FRAC);
}

uint32_t __m68k_strict_fmasf_bits(uint32_t A, uint32_t B, uint32_t C,
                                  unsigned Mode, unsigned *Flags) {
  uint32_t Inputs[3] = {A, B, C};
  int HasNaN = 0;
  uint32_t ChosenNaN = 0;
  uint32_t ChosenSNaN = 0;
  for (unsigned I = 0; I < 3; ++I) {
    if (!is_nan(Inputs[I]))
      continue;
    HasNaN = 1;
    if (!ChosenNaN)
      ChosenNaN = Inputs[I];
    if (is_snan(Inputs[I]) && !ChosenSNaN)
      ChosenSNaN = Inputs[I];
  }
  if (HasNaN) {
    uint32_t Chosen = ChosenSNaN ? ChosenSNaN : ChosenNaN;
    *Flags = ChosenSNaN ? M68K_STRICT_FMA_SNAN : 0;
    return Chosen | FMA_QUIET;
  }

  int AZero = is_zero(A), BZero = is_zero(B), CZero = is_zero(C);
  int AInf = is_inf(A), BInf = is_inf(B), CInf = is_inf(C);
  int ProductSign = ((A ^ B) & FMA_SIGN) != 0;
  int CSign = (C & FMA_SIGN) != 0;

  if ((AInf && BZero) || (BInf && AZero)) {
    *Flags = M68K_STRICT_FMA_INVALID;
    return FMA_CANONICAL_NAN;
  }
  if (AInf || BInf) {
    if (CInf && ProductSign != CSign) {
      *Flags = M68K_STRICT_FMA_INVALID;
      return FMA_CANONICAL_NAN;
    }
    *Flags = 0;
    return (ProductSign ? FMA_SIGN : 0) | FMA_EXP;
  }
  if (CInf) {
    *Flags = 0;
    return C;
  }

  if ((AZero || BZero) && CZero) {
    int Sign = ProductSign == CSign ? ProductSign : Mode == 3;
    *Flags = 0;
    return Sign ? FMA_SIGN : 0;
  }

  BigMagnitude Product, Addend;
  clear(&Product);
  clear(&Addend);
  int ProductScale = 0, AddendScale = 0;
  uint64_t ProductBits = 0;
  int ProductZero = AZero || BZero;
  int AddendZero = CZero;
  if (!ProductZero) {
    int AScale, BScale;
    uint32_t ASignificand = decode_significand(A, &AScale);
    uint32_t BSignificand = decode_significand(B, &BScale);
    ProductBits = multiply_significands(ASignificand, BSignificand);
    ProductScale = AScale + BScale;
  }
  if (!AddendZero) {
    uint32_t CSignificand = decode_significand(C, &AddendScale);
    set_shifted(&Addend, CSignificand, 0);
  }

  int Scale;
  if (ProductZero)
    Scale = AddendScale;
  else if (AddendZero)
    Scale = ProductScale;
  else
    Scale = ProductScale < AddendScale ? ProductScale : AddendScale;

  if (!ProductZero) {
    set_shifted(&Product, ProductBits, (unsigned)(ProductScale - Scale));
  }
  if (!AddendZero && AddendScale != Scale) {
    uint32_t CSignificand = decode_significand(C, &AddendScale);
    BigMagnitude Shifted;
    clear(&Shifted);
    set_shifted(&Shifted, CSignificand, (unsigned)(AddendScale - Scale));
    copy(&Addend, &Shifted);
  }

  int ResultSign;
  BigMagnitude Result;
  copy(&Result, &Product);
  if (ProductSign == CSign) {
    add(&Result, &Addend);
    ResultSign = ProductSign;
  } else {
    int Order = compare(&Product, &Addend);
    if (!Order) {
      *Flags = 0;
      return Mode == 3 ? FMA_SIGN : 0;
    }
    if (Order > 0) {
      subtract(&Result, &Addend);
      ResultSign = ProductSign;
    } else {
      copy(&Result, &Addend);
      subtract(&Result, &Product);
      ResultSign = CSign;
    }
  }
  return round_finite(&Result, Scale, Mode, ResultSign, Flags);
}
