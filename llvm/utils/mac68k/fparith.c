//===-- fparith.c - IEEE arithmetic for classic Mac 68K -------*- C -*-===//
#if defined(__clang__)
#pragma clang optimize off
#endif

typedef __UINT32_TYPE__ mac68k_fp_u32;
typedef unsigned long long mac68k_fp_u64;

union mac68k_fp_single { float value; mac68k_fp_u32 bits; };
union mac68k_fp_double { double value; mac68k_fp_u64 bits; };

static mac68k_fp_u32 mac68k_fp_single_bits(float value) {
  union mac68k_fp_single converted;
  converted.value = value;
  return converted.bits;
}
static float mac68k_fp_single_from_bits(mac68k_fp_u32 bits) {
  union mac68k_fp_single converted;
  converted.bits = bits;
  return converted.value;
}
static mac68k_fp_u64 mac68k_fp_double_bits(double value) {
  union mac68k_fp_double converted;
  converted.value = value;
  return converted.bits;
}
static double mac68k_fp_double_from_bits(mac68k_fp_u64 bits) {
  union mac68k_fp_double converted;
  converted.bits = bits;
  return converted.value;
}

static mac68k_fp_u64 mac68k_fp_shift_right_sticky(mac68k_fp_u64 value,
                                                   unsigned int shift) {
  if (shift == 0u)
    return value;
  if (shift >= 64u)
    return value != 0u;
  mac68k_fp_u64 discarded = value & (((mac68k_fp_u64)1u << shift) - 1u);
  return (value >> shift) | (discarded != 0u);
}

static void mac68k_fp_normalize32(mac68k_fp_u32 *significand, int *exponent) {
  const mac68k_fp_u32 implicit = 0x00800000u;
  if (*exponent != 0) {
    *significand |= implicit;
    return;
  }
  *exponent = 1;
  while ((*significand & implicit) == 0u) {
    *significand <<= 1;
    --*exponent;
  }
}

static void mac68k_fp_normalize64(mac68k_fp_u64 *significand, int *exponent) {
  const mac68k_fp_u64 implicit = (mac68k_fp_u64)1u << 52;
  if (*exponent != 0) {
    *significand |= implicit;
    return;
  }
  *exponent = 1;
  while ((*significand & implicit) == 0u) {
    *significand <<= 1;
    --*exponent;
  }
}

static mac68k_fp_u32 mac68k_fp_pack32(mac68k_fp_u32 sign, int exponent,
                                      mac68k_fp_u64 significand) {
  const mac68k_fp_u32 fraction_mask = 0x007fffffu;
  const mac68k_fp_u32 infinity = 0x7f800000u;
  if (exponent >= 255)
    return sign | infinity;
  if (exponent <= 0) {
    significand = mac68k_fp_shift_right_sticky(
        significand, (unsigned int)(1 - exponent));
    exponent = 0;
  }
  mac68k_fp_u32 result =
      sign | ((mac68k_fp_u32)exponent << 23) |
      ((mac68k_fp_u32)(significand >> 3) & fraction_mask);
  unsigned int round_bits = (unsigned int)(significand & 7u);
  if (round_bits > 4u || (round_bits == 4u && (result & 1u) != 0u))
    ++result;
  return result;
}

static mac68k_fp_u64 mac68k_fp_pack64(mac68k_fp_u64 sign, int exponent,
                                      mac68k_fp_u64 significand) {
  const mac68k_fp_u64 fraction_mask = ((mac68k_fp_u64)1u << 52) - 1u;
  const mac68k_fp_u64 infinity = (mac68k_fp_u64)0x7ffu << 52;
  if (exponent >= 2047)
    return sign | infinity;
  if (exponent <= 0) {
    significand = mac68k_fp_shift_right_sticky(
        significand, (unsigned int)(1 - exponent));
    exponent = 0;
  }
  mac68k_fp_u64 result =
      sign | ((mac68k_fp_u64)exponent << 52) |
      ((significand >> 3) & fraction_mask);
  unsigned int round_bits = (unsigned int)(significand & 7u);
  if (round_bits > 4u || (round_bits == 4u && (result & 1u) != 0u))
    ++result;
  return result;
}

static mac68k_fp_u32 mac68k_fp_add32_bits(mac68k_fp_u32 left,
                                          mac68k_fp_u32 right) {
  const mac68k_fp_u32 sign = 0x80000000u;
  const mac68k_fp_u32 fraction_mask = 0x007fffffu;
  const mac68k_fp_u32 implicit = 0x00800000u;
  const mac68k_fp_u32 infinity = 0x7f800000u;
  const mac68k_fp_u32 quiet = 0x00400000u;
  mac68k_fp_u32 left_abs = left & ~sign;
  mac68k_fp_u32 right_abs = right & ~sign;

  if (left_abs >= infinity || right_abs >= infinity) {
    if (left_abs > infinity)
      return left | quiet;
    if (right_abs > infinity)
      return right | quiet;
    if (left_abs == infinity) {
      if (right_abs == infinity && ((left ^ right) & sign) != 0u)
        return infinity | quiet;
      return left;
    }
    return right;
  }
  if (left_abs == 0u) {
    if (right_abs == 0u)
      return left & right;
    return right;
  }
  if (right_abs == 0u)
    return left;

  if (right_abs > left_abs) {
    mac68k_fp_u32 temporary = left;
    left = right;
    right = temporary;
    left_abs = left & ~sign;
    right_abs = right & ~sign;
  }

  int left_exponent = (int)(left_abs >> 23);
  int right_exponent = (int)(right_abs >> 23);
  mac68k_fp_u32 left_significand = left_abs & fraction_mask;
  mac68k_fp_u32 right_significand = right_abs & fraction_mask;
  mac68k_fp_normalize32(&left_significand, &left_exponent);
  mac68k_fp_normalize32(&right_significand, &right_exponent);

  mac68k_fp_u64 left_extended = (mac68k_fp_u64)left_significand << 3;
  mac68k_fp_u64 right_extended = (mac68k_fp_u64)right_significand << 3;
  right_extended = mac68k_fp_shift_right_sticky(
      right_extended, (unsigned int)(left_exponent - right_exponent));

  mac68k_fp_u32 result_sign = left & sign;
  if (((left ^ right) & sign) != 0u) {
    left_extended -= right_extended;
    if (left_extended == 0u)
      return 0u;
    while (left_extended < ((mac68k_fp_u64)implicit << 3)) {
      left_extended <<= 1;
      --left_exponent;
    }
  } else {
    left_extended += right_extended;
    if ((left_extended & ((mac68k_fp_u64)implicit << 4)) != 0u) {
      left_extended = mac68k_fp_shift_right_sticky(left_extended, 1u);
      ++left_exponent;
    }
  }
  return mac68k_fp_pack32(result_sign, left_exponent, left_extended);
}

static mac68k_fp_u64 mac68k_fp_add64_bits(mac68k_fp_u64 left,
                                          mac68k_fp_u64 right) {
  const mac68k_fp_u64 sign = (mac68k_fp_u64)1u << 63;
  const mac68k_fp_u64 fraction_mask = ((mac68k_fp_u64)1u << 52) - 1u;
  const mac68k_fp_u64 implicit = (mac68k_fp_u64)1u << 52;
  const mac68k_fp_u64 infinity = (mac68k_fp_u64)0x7ffu << 52;
  const mac68k_fp_u64 quiet = (mac68k_fp_u64)1u << 51;
  mac68k_fp_u64 left_abs = left & ~sign;
  mac68k_fp_u64 right_abs = right & ~sign;

  if (left_abs >= infinity || right_abs >= infinity) {
    if (left_abs > infinity)
      return left | quiet;
    if (right_abs > infinity)
      return right | quiet;
    if (left_abs == infinity) {
      if (right_abs == infinity && ((left ^ right) & sign) != 0u)
        return infinity | quiet;
      return left;
    }
    return right;
  }
  if (left_abs == 0u) {
    if (right_abs == 0u)
      return left & right;
    return right;
  }
  if (right_abs == 0u)
    return left;

  if (right_abs > left_abs) {
    mac68k_fp_u64 temporary = left;
    left = right;
    right = temporary;
    left_abs = left & ~sign;
    right_abs = right & ~sign;
  }

  int left_exponent = (int)(left_abs >> 52);
  int right_exponent = (int)(right_abs >> 52);
  mac68k_fp_u64 left_significand = left_abs & fraction_mask;
  mac68k_fp_u64 right_significand = right_abs & fraction_mask;
  mac68k_fp_normalize64(&left_significand, &left_exponent);
  mac68k_fp_normalize64(&right_significand, &right_exponent);

  mac68k_fp_u64 left_extended = left_significand << 3;
  mac68k_fp_u64 right_extended = right_significand << 3;
  right_extended = mac68k_fp_shift_right_sticky(
      right_extended, (unsigned int)(left_exponent - right_exponent));

  mac68k_fp_u64 result_sign = left & sign;
  if (((left ^ right) & sign) != 0u) {
    left_extended -= right_extended;
    if (left_extended == 0u)
      return 0u;
    while (left_extended < (implicit << 3)) {
      left_extended <<= 1;
      --left_exponent;
    }
  } else {
    left_extended += right_extended;
    if ((left_extended & (implicit << 4)) != 0u) {
      left_extended = mac68k_fp_shift_right_sticky(left_extended, 1u);
      ++left_exponent;
    }
  }
  return mac68k_fp_pack64(result_sign, left_exponent, left_extended);
}

static void mac68k_fp_wide_multiply64(mac68k_fp_u64 left,
                                      mac68k_fp_u64 right,
                                      mac68k_fp_u64 *high,
                                      mac68k_fp_u64 *low) {
  mac68k_fp_u64 left_low = (mac68k_fp_u32)left;
  mac68k_fp_u64 left_high = left >> 32;
  mac68k_fp_u64 right_low = (mac68k_fp_u32)right;
  mac68k_fp_u64 right_high = right >> 32;
  mac68k_fp_u64 product_ll = left_low * right_low;
  mac68k_fp_u64 product_lh = left_low * right_high;
  mac68k_fp_u64 product_hl = left_high * right_low;
  mac68k_fp_u64 product_hh = left_high * right_high;
  mac68k_fp_u64 middle = (product_ll >> 32) +
                         (mac68k_fp_u32)product_lh +
                         (mac68k_fp_u32)product_hl;
  *low = (middle << 32) | (mac68k_fp_u32)product_ll;
  *high = product_hh + (product_lh >> 32) + (product_hl >> 32) +
          (middle >> 32);
}

static mac68k_fp_u64 mac68k_fp_pair_shift_right_sticky(
    mac68k_fp_u64 high, mac68k_fp_u64 low, unsigned int shift) {
  mac68k_fp_u64 result = (high << (64u - shift)) | (low >> shift);
  mac68k_fp_u64 discarded = low & (((mac68k_fp_u64)1u << shift) - 1u);
  return result | (discarded != 0u);
}

static mac68k_fp_u32 mac68k_fp_mul32_bits(mac68k_fp_u32 left,
                                          mac68k_fp_u32 right) {
  const mac68k_fp_u32 sign = 0x80000000u;
  const mac68k_fp_u32 fraction_mask = 0x007fffffu;
  const mac68k_fp_u32 infinity = 0x7f800000u;
  const mac68k_fp_u32 quiet = 0x00400000u;
  mac68k_fp_u32 result_sign = (left ^ right) & sign;
  mac68k_fp_u32 left_abs = left & ~sign;
  mac68k_fp_u32 right_abs = right & ~sign;

  if (left_abs >= infinity || right_abs >= infinity ||
      left_abs == 0u || right_abs == 0u) {
    if (left_abs > infinity)
      return left | quiet;
    if (right_abs > infinity)
      return right | quiet;
    if (left_abs == infinity)
      return right_abs == 0u ? infinity | quiet : result_sign | infinity;
    if (right_abs == infinity)
      return left_abs == 0u ? infinity | quiet : result_sign | infinity;
    return result_sign;
  }

  int left_exponent = (int)(left_abs >> 23);
  int right_exponent = (int)(right_abs >> 23);
  mac68k_fp_u32 left_significand = left_abs & fraction_mask;
  mac68k_fp_u32 right_significand = right_abs & fraction_mask;
  mac68k_fp_normalize32(&left_significand, &left_exponent);
  mac68k_fp_normalize32(&right_significand, &right_exponent);

  mac68k_fp_u64 product =
      (mac68k_fp_u64)left_significand * right_significand;
  int exponent = left_exponent + right_exponent - 127;
  unsigned int shift;
  if ((product & ((mac68k_fp_u64)1u << 47)) != 0u) {
    ++exponent;
    shift = 21u;
  } else {
    shift = 20u;
  }
  mac68k_fp_u64 extended = mac68k_fp_shift_right_sticky(product, shift);
  return mac68k_fp_pack32(result_sign, exponent, extended);
}

static mac68k_fp_u64 mac68k_fp_mul64_bits(mac68k_fp_u64 left,
                                          mac68k_fp_u64 right) {
  const mac68k_fp_u64 sign = (mac68k_fp_u64)1u << 63;
  const mac68k_fp_u64 fraction_mask = ((mac68k_fp_u64)1u << 52) - 1u;
  const mac68k_fp_u64 infinity = (mac68k_fp_u64)0x7ffu << 52;
  const mac68k_fp_u64 quiet = (mac68k_fp_u64)1u << 51;
  mac68k_fp_u64 result_sign = (left ^ right) & sign;
  mac68k_fp_u64 left_abs = left & ~sign;
  mac68k_fp_u64 right_abs = right & ~sign;

  if (left_abs >= infinity || right_abs >= infinity ||
      left_abs == 0u || right_abs == 0u) {
    if (left_abs > infinity)
      return left | quiet;
    if (right_abs > infinity)
      return right | quiet;
    if (left_abs == infinity)
      return right_abs == 0u ? infinity | quiet : result_sign | infinity;
    if (right_abs == infinity)
      return left_abs == 0u ? infinity | quiet : result_sign | infinity;
    return result_sign;
  }

  int left_exponent = (int)(left_abs >> 52);
  int right_exponent = (int)(right_abs >> 52);
  mac68k_fp_u64 left_significand = left_abs & fraction_mask;
  mac68k_fp_u64 right_significand = right_abs & fraction_mask;
  mac68k_fp_normalize64(&left_significand, &left_exponent);
  mac68k_fp_normalize64(&right_significand, &right_exponent);

  mac68k_fp_u64 product_high;
  mac68k_fp_u64 product_low;
  mac68k_fp_wide_multiply64(left_significand, right_significand,
                            &product_high, &product_low);
  int exponent = left_exponent + right_exponent - 1023;
  unsigned int shift;
  if ((product_high & ((mac68k_fp_u64)1u << 41)) != 0u) {
    ++exponent;
    shift = 50u;
  } else {
    shift = 49u;
  }
  mac68k_fp_u64 extended = mac68k_fp_pair_shift_right_sticky(
      product_high, product_low, shift);
  return mac68k_fp_pack64(result_sign, exponent, extended);
}

static mac68k_fp_u32 mac68k_fp_div32_bits(mac68k_fp_u32 left,
                                          mac68k_fp_u32 right) {
  const mac68k_fp_u32 sign = 0x80000000u;
  const mac68k_fp_u32 fraction_mask = 0x007fffffu;
  const mac68k_fp_u32 infinity = 0x7f800000u;
  const mac68k_fp_u32 quiet = 0x00400000u;
  mac68k_fp_u32 result_sign = (left ^ right) & sign;
  mac68k_fp_u32 left_abs = left & ~sign;
  mac68k_fp_u32 right_abs = right & ~sign;

  if (left_abs >= infinity || right_abs >= infinity ||
      left_abs == 0u || right_abs == 0u) {
    if (left_abs > infinity)
      return left | quiet;
    if (right_abs > infinity)
      return right | quiet;
    if (left_abs == infinity)
      return right_abs == infinity ? infinity | quiet : result_sign | infinity;
    if (right_abs == infinity)
      return result_sign;
    if (left_abs == 0u)
      return right_abs == 0u ? infinity | quiet : result_sign;
    return result_sign | infinity;
  }

  int left_exponent = (int)(left_abs >> 23);
  int right_exponent = (int)(right_abs >> 23);
  mac68k_fp_u32 left_significand = left_abs & fraction_mask;
  mac68k_fp_u32 right_significand = right_abs & fraction_mask;
  mac68k_fp_normalize32(&left_significand, &left_exponent);
  mac68k_fp_normalize32(&right_significand, &right_exponent);

  int exponent = left_exponent - right_exponent + 127;
  mac68k_fp_u64 numerator = left_significand;
  mac68k_fp_u64 denominator = right_significand;
  if (numerator < denominator) {
    numerator <<= 1;
    --exponent;
  }
  mac68k_fp_u64 remainder = numerator - denominator;
  mac68k_fp_u64 quotient = 1u;
  for (unsigned int bit = 0; bit != 26u; ++bit) {
    remainder <<= 1;
    quotient <<= 1;
    if (remainder >= denominator) {
      remainder -= denominator;
      quotient |= 1u;
    }
  }
  if (remainder != 0u)
    quotient |= 1u;
  return mac68k_fp_pack32(result_sign, exponent, quotient);
}

static mac68k_fp_u64 mac68k_fp_div64_bits(mac68k_fp_u64 left,
                                          mac68k_fp_u64 right) {
  const mac68k_fp_u64 sign = (mac68k_fp_u64)1u << 63;
  const mac68k_fp_u64 fraction_mask = ((mac68k_fp_u64)1u << 52) - 1u;
  const mac68k_fp_u64 infinity = (mac68k_fp_u64)0x7ffu << 52;
  const mac68k_fp_u64 quiet = (mac68k_fp_u64)1u << 51;
  mac68k_fp_u64 result_sign = (left ^ right) & sign;
  mac68k_fp_u64 left_abs = left & ~sign;
  mac68k_fp_u64 right_abs = right & ~sign;

  if (left_abs >= infinity || right_abs >= infinity ||
      left_abs == 0u || right_abs == 0u) {
    if (left_abs > infinity)
      return left | quiet;
    if (right_abs > infinity)
      return right | quiet;
    if (left_abs == infinity)
      return right_abs == infinity ? infinity | quiet : result_sign | infinity;
    if (right_abs == infinity)
      return result_sign;
    if (left_abs == 0u)
      return right_abs == 0u ? infinity | quiet : result_sign;
    return result_sign | infinity;
  }

  int left_exponent = (int)(left_abs >> 52);
  int right_exponent = (int)(right_abs >> 52);
  mac68k_fp_u64 left_significand = left_abs & fraction_mask;
  mac68k_fp_u64 right_significand = right_abs & fraction_mask;
  mac68k_fp_normalize64(&left_significand, &left_exponent);
  mac68k_fp_normalize64(&right_significand, &right_exponent);

  int exponent = left_exponent - right_exponent + 1023;
  mac68k_fp_u64 numerator = left_significand;
  mac68k_fp_u64 denominator = right_significand;
  if (numerator < denominator) {
    numerator <<= 1;
    --exponent;
  }
  mac68k_fp_u64 remainder = numerator - denominator;
  mac68k_fp_u64 quotient = 1u;
  for (unsigned int bit = 0; bit != 55u; ++bit) {
    remainder <<= 1;
    quotient <<= 1;
    if (remainder >= denominator) {
      remainder -= denominator;
      quotient |= 1u;
    }
  }
  if (remainder != 0u)
    quotient |= 1u;
  return mac68k_fp_pack64(result_sign, exponent, quotient);
}

float __addsf3(float left, float right) {
  return mac68k_fp_single_from_bits(mac68k_fp_add32_bits(
      mac68k_fp_single_bits(left), mac68k_fp_single_bits(right)));
}
float __subsf3(float left, float right) {
  return mac68k_fp_single_from_bits(mac68k_fp_add32_bits(
      mac68k_fp_single_bits(left),
      mac68k_fp_single_bits(right) ^ 0x80000000u));
}
float __mulsf3(float left, float right) {
  return mac68k_fp_single_from_bits(mac68k_fp_mul32_bits(
      mac68k_fp_single_bits(left), mac68k_fp_single_bits(right)));
}
float __divsf3(float left, float right) {
  return mac68k_fp_single_from_bits(mac68k_fp_div32_bits(
      mac68k_fp_single_bits(left), mac68k_fp_single_bits(right)));
}
double __adddf3(double left, double right) {
  return mac68k_fp_double_from_bits(mac68k_fp_add64_bits(
      mac68k_fp_double_bits(left), mac68k_fp_double_bits(right)));
}
double __subdf3(double left, double right) {
  return mac68k_fp_double_from_bits(mac68k_fp_add64_bits(
      mac68k_fp_double_bits(left),
      mac68k_fp_double_bits(right) ^ ((mac68k_fp_u64)1u << 63)));
}
double __muldf3(double left, double right) {
  return mac68k_fp_double_from_bits(mac68k_fp_mul64_bits(
      mac68k_fp_double_bits(left), mac68k_fp_double_bits(right)));
}
double __divdf3(double left, double right) {
  return mac68k_fp_double_from_bits(mac68k_fp_div64_bits(
      mac68k_fp_double_bits(left), mac68k_fp_double_bits(right)));
}

#if defined(__clang__)
#pragma clang optimize on
#endif
