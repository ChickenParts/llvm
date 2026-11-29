//===-- hard-float-strict-fma.c - M68k integer FMA -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hard-float-strict-fma.h"

/* Binary64's most distant exact product and addend span 3172 bits. */
#define FMA_MAX_LIMBS 50
#define FMA_F32_LIMBS 8
#define FMA_WORD_BITS 64

typedef struct {
  uint64_t *Limb;
  unsigned Count;
} BigMagnitude;

typedef struct {
  unsigned FractionBits;
  unsigned ExponentBits;
  unsigned Bias;
  unsigned LimbCount;
  uint64_t SignMask;
  uint64_t ExponentMask;
  uint64_t FractionMask;
  uint64_t QuietBit;
  uint64_t CanonicalNaN;
} FMAFormat;

static FMAFormat get_format(unsigned Width) {
  FMAFormat Format;
  Format.FractionBits = Width == 32 ? 23 : 52;
  Format.ExponentBits = Width == 32 ? 8 : 11;
  Format.Bias = Width == 32 ? 127 : 1023;
  Format.LimbCount = Width == 32 ? FMA_F32_LIMBS : FMA_MAX_LIMBS;
  Format.SignMask = UINT64_C(1) << (Width - 1);
  Format.FractionMask = (UINT64_C(1) << Format.FractionBits) - 1;
  Format.ExponentMask =
      ((UINT64_C(1) << Format.ExponentBits) - 1) << Format.FractionBits;
  Format.QuietBit = UINT64_C(1) << (Format.FractionBits - 1);
  Format.CanonicalNaN = Format.ExponentMask | Format.QuietBit;
  return Format;
}

/* Keep the integer kernel self-contained; compiler-rt builtins must not call
 * libc memory routines. Volatile accesses also keep these loops explicit. */
static void clear(BigMagnitude *Value) {
  volatile uint64_t *Limb = Value->Limb;
  for (unsigned I = 0; I < Value->Count; ++I)
    Limb[I] = 0;
}

static void copy(BigMagnitude *Destination, const BigMagnitude *Source) {
  volatile uint64_t *Out = Destination->Limb;
  const volatile uint64_t *In = Source->Limb;
  for (unsigned I = 0; I < Destination->Count; ++I)
    Out[I] = In[I];
}

static void add_word(BigMagnitude *Value, unsigned Index, uint64_t Word) {
  while (Word && Index < Value->Count) {
    uint64_t Old = Value->Limb[Index];
    uint64_t Sum = Old + Word;
    Value->Limb[Index] = Sum;
    Word = Sum < Old;
    ++Index;
  }
}

static void add_shifted_word(BigMagnitude *Value, uint64_t Bits,
                             unsigned Shift) {
  unsigned Index = Shift / FMA_WORD_BITS;
  unsigned Offset = Shift % FMA_WORD_BITS;
  add_word(Value, Index, Bits << Offset);
  if (Offset)
    add_word(Value, Index + 1, Bits >> (FMA_WORD_BITS - Offset));
}

static void multiply_significands(BigMagnitude *Product, uint64_t A,
                                  uint64_t B, unsigned Precision) {
  if (Precision == 24) {
    uint32_t A0 = (uint32_t)A & UINT32_C(0xffff);
    uint32_t A1 = (uint32_t)(A >> 16);
    uint32_t B0 = (uint32_t)B & UINT32_C(0xffff);
    uint32_t B1 = (uint32_t)(B >> 16);
    uint32_t P00 = A0 * B0;
    uint32_t P01 = A0 * B1;
    uint32_t P10 = A1 * B0;
    uint32_t P11 = A1 * B1;
    Product->Limb[0] = (uint64_t)P00 + ((uint64_t)P01 << 16) +
                       ((uint64_t)P10 << 16) + ((uint64_t)P11 << 32);
    return;
  }
  for (unsigned I = 0; I < Precision && A; ++I, A >>= 1)
    if (A & 1)
      add_shifted_word(Product, B, I);
}

static int is_nan(uint64_t Bits, const FMAFormat *Format) {
  return (Bits & Format->ExponentMask) == Format->ExponentMask &&
         (Bits & Format->FractionMask) != 0;
}

static int is_snan(uint64_t Bits, const FMAFormat *Format) {
  return is_nan(Bits, Format) && !(Bits & Format->QuietBit);
}

static int is_inf(uint64_t Bits, const FMAFormat *Format) {
  return (Bits & ~Format->SignMask) == Format->ExponentMask;
}

static int is_zero(uint64_t Bits, const FMAFormat *Format) {
  return (Bits & ~Format->SignMask) == 0;
}

static uint64_t decode_significand(uint64_t Bits, const FMAFormat *Format,
                                   int *Scale) {
  unsigned Exponent =
      (unsigned)((Bits & Format->ExponentMask) >> Format->FractionBits);
  uint64_t Fraction = Bits & Format->FractionMask;
  if (!Exponent) {
    *Scale = 1 - (int)Format->Bias - (int)Format->FractionBits;
    return Fraction;
  }
  *Scale = (int)Exponent - (int)Format->Bias - (int)Format->FractionBits;
  return (UINT64_C(1) << Format->FractionBits) | Fraction;
}

static void set_bit(BigMagnitude *Value, unsigned Position) {
  if (Position < Value->Count * FMA_WORD_BITS)
    Value->Limb[Position / FMA_WORD_BITS] |=
        UINT64_C(1) << (Position % FMA_WORD_BITS);
}

static void set_shifted(BigMagnitude *Value, uint64_t Bits, unsigned Shift) {
  for (unsigned I = 0; Bits; ++I, Bits >>= 1)
    if (Bits & 1)
      set_bit(Value, Shift + I);
}

static void shift_left(BigMagnitude *Value, unsigned Shift) {
  unsigned WordShift = Shift / FMA_WORD_BITS;
  unsigned BitShift = Shift % FMA_WORD_BITS;
  for (unsigned I = Value->Count; I != 0; --I) {
    unsigned Destination = I - 1;
    uint64_t Word = 0;
    if (Destination >= WordShift) {
      unsigned Source = Destination - WordShift;
      Word = Value->Limb[Source] << BitShift;
      if (BitShift && Source)
        Word |= Value->Limb[Source - 1] >> (FMA_WORD_BITS - BitShift);
    }
    Value->Limb[Destination] = Word;
  }
}

static unsigned bit_length(const BigMagnitude *Value) {
  for (unsigned I = Value->Count; I != 0; --I) {
    uint64_t Word = Value->Limb[I - 1];
    if (Word) {
      unsigned Length = 1;
      while (Word >>= 1)
        ++Length;
      return (I - 1) * FMA_WORD_BITS + Length;
    }
  }
  return 0;
}

static unsigned bit_at(const BigMagnitude *Value, unsigned Position) {
  if (Position >= Value->Count * FMA_WORD_BITS)
    return 0;
  return (unsigned)((Value->Limb[Position / FMA_WORD_BITS] >>
                     (Position % FMA_WORD_BITS)) & 1);
}

/* Return whether any of the low Count bits are set. */
static int any_below(const BigMagnitude *Value, unsigned Count) {
  unsigned FullWords = Count / FMA_WORD_BITS;
  unsigned Remaining = Count % FMA_WORD_BITS;
  if (FullWords > Value->Count)
    FullWords = Value->Count;
  for (unsigned I = 0; I < FullWords; ++I)
    if (Value->Limb[I])
      return 1;
  if (Remaining && FullWords < Value->Count) {
    uint64_t Mask = (UINT64_C(1) << Remaining) - 1;
    if (Value->Limb[FullWords] & Mask)
      return 1;
  }
  return 0;
}

static uint64_t extract_shifted(const BigMagnitude *Value, unsigned Shift,
                                unsigned Count) {
  uint64_t Result = 0;
  for (unsigned I = 0; I < Count; ++I)
    if (bit_at(Value, Shift + I))
      Result |= UINT64_C(1) << I;
  return Result;
}

static int compare(const BigMagnitude *A, const BigMagnitude *B) {
  for (unsigned I = A->Count; I != 0; --I) {
    if (A->Limb[I - 1] < B->Limb[I - 1])
      return -1;
    if (A->Limb[I - 1] > B->Limb[I - 1])
      return 1;
  }
  return 0;
}

static void add(BigMagnitude *A, const BigMagnitude *B) {
  uint64_t Carry = 0;
  for (unsigned I = 0; I < A->Count; ++I) {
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
  for (unsigned I = 0; I < A->Count; ++I) {
    uint64_t First = A->Limb[I] - B->Limb[I];
    uint64_t BorrowFirst = A->Limb[I] < B->Limb[I];
    uint64_t Second = First - Borrow;
    uint64_t BorrowSecond = First < Borrow;
    A->Limb[I] = Second;
    Borrow = BorrowFirst | BorrowSecond;
  }
}

static int should_increment(unsigned Mode, int Sign, uint64_t Quotient,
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
  return Mode == 1 || Mode == 4 || (Mode == 2 && !Sign) ||
         (Mode == 3 && Sign);
}

static uint64_t round_finite(const BigMagnitude *Magnitude, int Scale,
                             unsigned Mode, int Sign,
                             const FMAFormat *Format, unsigned *Flags) {
  unsigned Precision = Format->FractionBits + 1;
  unsigned Length = bit_length(Magnitude);
  int Exponent = Scale + (int)Length - 1;
  int MinNormalExponent = 1 - (int)Format->Bias;
  int MaxExponent = (int)Format->Bias;
  int Tiny = Exponent < MinNormalExponent;
  int TargetScale = Tiny ? MinNormalExponent - (int)Format->FractionBits
                         : Exponent - (int)Format->FractionBits;
  int Shift = TargetScale - Scale;
  uint64_t Quotient;
  unsigned Guard = 0;
  int Sticky = 0;

  if (Shift > 0) {
    Quotient = extract_shifted(Magnitude, (unsigned)Shift, Precision + 1);
    Guard = bit_at(Magnitude, (unsigned)Shift - 1);
    Sticky = any_below(Magnitude, (unsigned)Shift - 1);
  } else {
    /* The exact value has at most Precision significant bits here. */
    Quotient = Magnitude->Limb[0] << (unsigned)-Shift;
  }

  *Flags = Tiny ? M68K_STRICT_FMA_TINY : 0;
  if (Guard || Sticky)
    *Flags |= M68K_STRICT_FMA_INEXACT;
  if (should_increment(Mode, Sign, Quotient, Guard, Sticky))
    ++Quotient;

  if (Tiny) {
    uint64_t ExponentField =
        Quotient >= (UINT64_C(1) << Format->FractionBits) ? 1 : 0;
    uint64_t Fraction = ExponentField
                            ? Quotient - (UINT64_C(1) << Format->FractionBits)
                            : Quotient;
    return (Sign ? Format->SignMask : 0) |
           (ExponentField << Format->FractionBits) | Fraction;
  }

  if (Quotient >= (UINT64_C(1) << Precision)) {
    Quotient >>= 1;
    ++Exponent;
  }
  if (Exponent > MaxExponent) {
    *Flags = M68K_STRICT_FMA_OVERFLOW | M68K_STRICT_FMA_INEXACT;
    uint64_t ExponentField = (UINT64_C(1) << Format->ExponentBits) - 1;
    uint64_t Result = overflow_to_infinity(Mode, Sign)
                          ? Format->ExponentMask
                          : ((ExponentField - 1) << Format->FractionBits) |
                                Format->FractionMask;
    return (Sign ? Format->SignMask : 0) | Result;
  }

  return (Sign ? Format->SignMask : 0) |
         ((uint64_t)(Exponent + (int)Format->Bias) << Format->FractionBits) |
         (Quotient & Format->FractionMask);
}

static uint64_t strict_fma_bits(uint64_t A, uint64_t B, uint64_t C,
                                unsigned Width, unsigned Mode,
                                unsigned *Flags) {
  FMAFormat Format = get_format(Width);
  uint64_t Inputs[3] = {A, B, C};
  int HasNaN = 0;
  uint64_t ChosenNaN = 0;
  uint64_t ChosenSNaN = 0;
  for (unsigned I = 0; I < 3; ++I) {
    if (!is_nan(Inputs[I], &Format))
      continue;
    HasNaN = 1;
    if (!ChosenNaN)
      ChosenNaN = Inputs[I];
    if (is_snan(Inputs[I], &Format) && !ChosenSNaN)
      ChosenSNaN = Inputs[I];
  }
  if (HasNaN) {
    uint64_t Chosen = ChosenSNaN ? ChosenSNaN : ChosenNaN;
    *Flags = ChosenSNaN ? M68K_STRICT_FMA_SNAN : 0;
    return Chosen | Format.QuietBit;
  }

  int AZero = is_zero(A, &Format), BZero = is_zero(B, &Format);
  int CZero = is_zero(C, &Format);
  int AInf = is_inf(A, &Format), BInf = is_inf(B, &Format);
  int CInf = is_inf(C, &Format);
  int ProductSign = ((A ^ B) & Format.SignMask) != 0;
  int CSign = (C & Format.SignMask) != 0;

  if ((AInf && BZero) || (BInf && AZero)) {
    *Flags = M68K_STRICT_FMA_INVALID;
    return Format.CanonicalNaN;
  }
  if (AInf || BInf) {
    if (CInf && ProductSign != CSign) {
      *Flags = M68K_STRICT_FMA_INVALID;
      return Format.CanonicalNaN;
    }
    *Flags = 0;
    return (ProductSign ? Format.SignMask : 0) | Format.ExponentMask;
  }
  if (CInf) {
    *Flags = 0;
    return C;
  }

  if ((AZero || BZero) && CZero) {
    int Sign = ProductSign == CSign ? ProductSign : Mode == 3;
    *Flags = 0;
    return Sign ? Format.SignMask : 0;
  }

  uint64_t ProductWords[Format.LimbCount];
  uint64_t AddendWords[Format.LimbCount];
  uint64_t ResultWords[Format.LimbCount];
  BigMagnitude Product = {ProductWords, Format.LimbCount};
  BigMagnitude Addend = {AddendWords, Format.LimbCount};
  BigMagnitude Result = {ResultWords, Format.LimbCount};
  clear(&Product);
  clear(&Addend);
  int ProductScale = 0, AddendScale = 0;
  uint64_t ProductA = 0, ProductB = 0, AddendBits = 0;
  int ProductZero = AZero || BZero;
  int AddendZero = CZero;
  unsigned Precision = Format.FractionBits + 1;
  if (!ProductZero) {
    ProductA = decode_significand(A, &Format, &ProductScale);
    int BScale;
    ProductB = decode_significand(B, &Format, &BScale);
    ProductScale += BScale;
  }
  if (!AddendZero)
    AddendBits = decode_significand(C, &Format, &AddendScale);

  int Scale;
  if (ProductZero)
    Scale = AddendScale;
  else if (AddendZero)
    Scale = ProductScale;
  else
    Scale = ProductScale < AddendScale ? ProductScale : AddendScale;

  if (!ProductZero) {
    multiply_significands(&Product, ProductA, ProductB, Precision);
    if (ProductScale != Scale)
      shift_left(&Product, (unsigned)(ProductScale - Scale));
  }
  if (!AddendZero)
    set_shifted(&Addend, AddendBits, (unsigned)(AddendScale - Scale));

  int ResultSign;
  copy(&Result, &Product);
  if (ProductSign == CSign) {
    add(&Result, &Addend);
    ResultSign = ProductSign;
  } else {
    int Order = compare(&Product, &Addend);
    if (!Order) {
      *Flags = 0;
      return Mode == 3 ? Format.SignMask : 0;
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
  return round_finite(&Result, Scale, Mode, ResultSign, &Format, Flags);
}

uint32_t __m68k_strict_fmasf_bits(uint32_t A, uint32_t B, uint32_t C,
                                  unsigned Mode, unsigned *Flags) {
  return (uint32_t)strict_fma_bits(A, B, C, 32, Mode, Flags);
}

uint64_t __m68k_strict_fmadf_bits(uint32_t Ah, uint32_t Al, uint32_t Bh,
                                  uint32_t Bl, uint32_t Ch, uint32_t Cl,
                                  unsigned Mode, unsigned *Flags) {
  uint64_t A = ((uint64_t)Ah << 32) | Al;
  uint64_t B = ((uint64_t)Bh << 32) | Bl;
  uint64_t C = ((uint64_t)Ch << 32) | Cl;
  return strict_fma_bits(A, B, C, 64, Mode, Flags);
}
