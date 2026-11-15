#include <stdint.h>
#include <stdio.h>

typedef void (*to_operation)(uint32_t, void *, uint32_t *, uint32_t *,
                             uint32_t *, uint32_t *);
typedef void (*from_operation)(const void *, uint32_t *, uint32_t *,
                               uint32_t *, uint32_t *, uint32_t *);

#define DECLARE_TO(SIGN, WIDTH, FP, MODE)                                      \
  extern void raw_to_##SIGN##_i##WIDTH##_##FP##_##MODE(                       \
      uint32_t, void *, uint32_t *, uint32_t *, uint32_t *, uint32_t *)
#define DECLARE_TO_WIDTHS(SIGN, FP, MODE)                                      \
  DECLARE_TO(SIGN, 1, FP, MODE);                                               \
  DECLARE_TO(SIGN, 7, FP, MODE);                                               \
  DECLARE_TO(SIGN, 8, FP, MODE);                                               \
  DECLARE_TO(SIGN, 16, FP, MODE);                                              \
  DECLARE_TO(SIGN, 24, FP, MODE);                                              \
  DECLARE_TO(SIGN, 31, FP, MODE)
#define DECLARE_TO_MODES(SIGN, FP)                                             \
  DECLARE_TO_WIDTHS(SIGN, FP, dynamic);                                        \
  DECLARE_TO_WIDTHS(SIGN, FP, nearest);                                        \
  DECLARE_TO_WIDTHS(SIGN, FP, zero);                                           \
  DECLARE_TO_WIDTHS(SIGN, FP, up);                                             \
  DECLARE_TO_WIDTHS(SIGN, FP, down);                                           \
  DECLARE_TO_WIDTHS(SIGN, FP, away)
#define DECLARE_TO_ALL(SIGN)                                                   \
  DECLARE_TO_MODES(SIGN, f32);                                                 \
  DECLARE_TO_MODES(SIGN, f64)
DECLARE_TO_ALL(signed);
DECLARE_TO_ALL(unsigned);

#define DECLARE_FROM(SIGN, WIDTH, FP)                                          \
  extern void raw_from_##SIGN##_i##WIDTH##_##FP(                             \
      const void *, uint32_t *, uint32_t *, uint32_t *, uint32_t *, uint32_t *)
#define DECLARE_FROM_WIDTHS(SIGN, FP)                                          \
  DECLARE_FROM(SIGN, 1, FP);                                                   \
  DECLARE_FROM(SIGN, 7, FP);                                                   \
  DECLARE_FROM(SIGN, 8, FP);                                                   \
  DECLARE_FROM(SIGN, 16, FP);                                                  \
  DECLARE_FROM(SIGN, 24, FP);                                                  \
  DECLARE_FROM(SIGN, 31, FP)
DECLARE_FROM_WIDTHS(signed, f32);
DECLARE_FROM_WIDTHS(unsigned, f32);
DECLARE_FROM_WIDTHS(signed, f64);
DECLARE_FROM_WIDTHS(unsigned, f64);

#define TO_ROW(SIGN, FP, MODE)                                                 \
  {raw_to_##SIGN##_i1_##FP##_##MODE, raw_to_##SIGN##_i7_##FP##_##MODE,        \
   raw_to_##SIGN##_i8_##FP##_##MODE, raw_to_##SIGN##_i16_##FP##_##MODE,       \
   raw_to_##SIGN##_i24_##FP##_##MODE, raw_to_##SIGN##_i31_##FP##_##MODE}
#define TO_MODE_TABLE(SIGN, FP)                                                \
  {TO_ROW(SIGN, FP, dynamic), TO_ROW(SIGN, FP, nearest),                      \
   TO_ROW(SIGN, FP, zero), TO_ROW(SIGN, FP, up),                              \
   TO_ROW(SIGN, FP, down), TO_ROW(SIGN, FP, away)}
static const to_operation to_operations[2][2][6][6] = {
    {TO_MODE_TABLE(unsigned, f32), TO_MODE_TABLE(unsigned, f64)},
    {TO_MODE_TABLE(signed, f32), TO_MODE_TABLE(signed, f64)},
};

#define FROM_ROW(SIGN, FP)                                                     \
  {raw_from_##SIGN##_i1_##FP, raw_from_##SIGN##_i7_##FP,                      \
   raw_from_##SIGN##_i8_##FP, raw_from_##SIGN##_i16_##FP,                     \
   raw_from_##SIGN##_i24_##FP, raw_from_##SIGN##_i31_##FP}
static const from_operation from_operations[2][2][6] = {
    {FROM_ROW(unsigned, f32), FROM_ROW(signed, f32)},
    {FROM_ROW(unsigned, f64), FROM_ROW(signed, f64)},
};

extern void raw_unused_to_unsigned_i31_f32_dynamic(uint32_t);
extern void raw_select_to_i7_f32(uint32_t, uint32_t, uint32_t, void *,
                                 uint32_t *, uint32_t *, uint32_t *, uint32_t *);
extern void raw_phi_to_i7_f32(uint32_t, uint32_t, void *, uint32_t *,
                              uint32_t *, uint32_t *, uint32_t *);
extern void raw_roundtrip_signed_i7_f32(uint32_t, uint32_t *, uint32_t *,
                                        uint32_t *, uint32_t *, uint32_t *);

static const unsigned widths[6] = {1, 7, 8, 16, 24, 31};
static const uint32_t seed_status = UINT32_C(0x015a55a0);
static const uint32_t precision_bits[3] = {0x00U, 0x40U, 0x80U};
static const uint32_t fpcr_rounding_bits[4] = {0x00U, 0x10U, 0x20U, 0x30U};
/* Oracle modes: zero, nearest-even, upward, downward, nearest-away. */
static const unsigned dynamic_oracle_modes[4] = {1U, 0U, 3U, 2U};
static const unsigned metadata_oracle_modes[6] = {1U, 1U, 0U, 2U, 3U, 4U};

static void set_environment(uint32_t control) {
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                   : : "d"(control), "d"(seed_status) : "memory");
}

static uint32_t read_status(void) {
  uint32_t status;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) : : "memory");
  return status;
}

static uint32_t read_control(void) {
  uint32_t control;
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) : : "memory");
  return control;
}

static uint32_t width_mask(unsigned width) {
  return (UINT32_C(1) << width) - 1U;
}

static int64_t narrow_value(uint32_t raw, unsigned width, unsigned is_signed) {
  uint32_t bits = raw & width_mask(width);
  if (is_signed && (bits & (UINT32_C(1) << (width - 1))))
    return (int64_t)bits - (INT64_C(1) << width);
  return bits;
}

static unsigned highest_bit(uint64_t value) {
  unsigned bit = 0;
  while (value >>= 1)
    ++bit;
  return bit;
}

/* Integer-only IEEE encoder; no host floating-point operation is used. */
static uint64_t encode_integer_fp(int64_t value, unsigned fp_width,
                                 unsigned mode, unsigned *inexact) {
  const unsigned fraction_bits = fp_width == 32 ? 23U : 52U;
  const unsigned bias = fp_width == 32 ? 127U : 1023U;
  const uint64_t fraction_mask = (UINT64_C(1) << fraction_bits) - 1U;
  const unsigned negative = value < 0;
  uint64_t magnitude = negative ? (uint64_t)-value : (uint64_t)value;
  if (magnitude == 0) {
    *inexact = 0;
    return 0;
  }

  unsigned exponent = highest_bit(magnitude);
  uint64_t significand;
  uint64_t remainder = 0;
  unsigned shift = exponent > fraction_bits ? exponent - fraction_bits : 0U;
  if (shift == 0) {
    significand = magnitude << (fraction_bits - exponent);
  } else {
    significand = magnitude >> shift;
    remainder = magnitude & ((UINT64_C(1) << shift) - 1U);
  }

  unsigned increment = 0;
  if (remainder != 0) {
    uint64_t halfway = UINT64_C(1) << (shift - 1U);
    switch (mode) {
    case 1: /* nearest, ties to even */
      increment = remainder > halfway ||
                  (remainder == halfway && (significand & 1U));
      break;
    case 2: /* toward positive infinity */
      increment = !negative;
      break;
    case 3: /* toward negative infinity */
      increment = negative;
      break;
    case 4: /* nearest, ties away from zero */
      increment = remainder >= halfway;
      break;
    default: /* toward zero */
      break;
    }
  }
  *inexact = remainder != 0;
  significand += increment;
  if (significand == (UINT64_C(1) << (fraction_bits + 1U))) {
    significand >>= 1;
    ++exponent;
  }

  uint64_t bits = ((uint64_t)(exponent + bias) << fraction_bits) |
                  (significand & fraction_mask);
  if (negative)
    bits |= UINT64_C(1) << (fp_width - 1U);
  return bits;
}

static uint64_t expected_to_fp(uint32_t raw, unsigned width,
                               unsigned is_signed, unsigned fp_width,
                               unsigned mode, unsigned *inexact) {
  return encode_integer_fp(narrow_value(raw, width, is_signed), fp_width,
                           mode, inexact);
}

static uint32_t expected_to_status(uint64_t bits, unsigned fp_width,
                                   unsigned inexact) {
  uint64_t sign_bit = UINT64_C(1) << (fp_width - 1U);
  uint32_t cc = bits == 0 ? 0x04000000U : (bits & sign_bit) ? 0x08000000U : 0;
  return (seed_status & 0xf0ff00ffU) | cc | (inexact ? 0x208U : 0U);
}

static uint32_t expected_from_status(uint32_t before, unsigned inexact) {
  return (before & 0xffff00ffU) | (inexact ? 0x208U : 0U);
}

static int fail(const char *what, unsigned width, unsigned fp_width,
                unsigned is_signed, uint32_t input, uint64_t expected,
                uint64_t actual) {
  fprintf(stderr,
          "%s i%u f%u %s input=0x%08lx expected=0x%016llx got=0x%016llx\n",
          what, width, fp_width, is_signed ? "signed" : "unsigned",
          (unsigned long)input, (unsigned long long)expected,
          (unsigned long long)actual);
  return 1;
}

static unsigned make_integer_inputs(unsigned width, unsigned is_signed,
                                    uint32_t inputs[12]) {
  uint64_t maximum = (UINT64_C(1) << width) - 1U;
  int64_t signed_minimum = -(INT64_C(1) << (width - 1U));
  int64_t signed_maximum = (INT64_C(1) << (width - 1U)) - 1;
  int64_t signed_candidates[] = {-16777217, signed_minimum, -3, -1, 0, 1,
                                  2, 3, 16777217, signed_maximum};
  uint64_t unsigned_candidates[] = {0, 1, 2, 3, 16777217,
                                     maximum / 2U, maximum - 1U, maximum};
  unsigned count = 0;
  if (is_signed) {
    for (unsigned i = 0; i < sizeof(signed_candidates) / sizeof(signed_candidates[0]); ++i) {
      int64_t value = signed_candidates[i];
      if (value < signed_minimum || value > signed_maximum)
        continue;
      uint32_t raw = (uint32_t)value & width_mask(width);
      unsigned duplicate = 0;
      for (unsigned j = 0; j < count; ++j)
        duplicate |= inputs[j] == raw;
      if (!duplicate)
        inputs[count++] = raw;
    }
  } else {
    for (unsigned i = 0; i < sizeof(unsigned_candidates) / sizeof(unsigned_candidates[0]); ++i) {
      uint64_t value = unsigned_candidates[i];
      if (value > maximum)
        continue;
      uint32_t raw = (uint32_t)value;
      unsigned duplicate = 0;
      for (unsigned j = 0; j < count; ++j)
        duplicate |= inputs[j] == raw;
      if (!duplicate)
        inputs[count++] = raw;
    }
  }
  return count;
}

static int check_to_fp(void) {
  for (unsigned precision = 0; precision < 3; ++precision) {
    for (unsigned fpcr_mode = 0; fpcr_mode < 4; ++fpcr_mode) {
      uint32_t control = precision_bits[precision] | fpcr_rounding_bits[fpcr_mode];
      for (unsigned metadata = 0; metadata < 6; ++metadata) {
        unsigned oracle_mode = metadata == 0 ? dynamic_oracle_modes[fpcr_mode]
                                             : metadata_oracle_modes[metadata];
        for (unsigned is_signed = 0; is_signed < 2; ++is_signed) {
          for (unsigned fp_index = 0; fp_index < 2; ++fp_index) {
            unsigned fp_width = fp_index == 0 ? 32U : 64U;
            for (unsigned width_index = 0; width_index < 6; ++width_index) {
              unsigned width = widths[width_index];
              uint32_t inputs[12];
              unsigned input_count = make_integer_inputs(width, is_signed, inputs);
              for (unsigned i = 0; i < input_count; ++i) {
                unsigned inexact;
                uint64_t expected = expected_to_fp(inputs[i], width, is_signed,
                                                   fp_width, oracle_mode,
                                                   &inexact);
                uint32_t status_before = ~0U, status_after = ~0U;
                uint32_t control_before = ~0U, control_after = ~0U;
                uint32_t bits32 = 0;
                uint64_t bits64 = 0;
                void *output = fp_index == 0 ? (void *)&bits32 : (void *)&bits64;
                set_environment(control);
                to_operations[is_signed][fp_index][metadata][width_index](
                    inputs[i], output, &status_before, &status_after,
                    &control_before, &control_after);
                uint64_t actual = fp_index == 0 ? bits32 : bits64;
                if (actual != expected)
                  return fail("int-to-fp bits", width, fp_width, is_signed,
                              inputs[i], expected, actual);
                if (status_before != seed_status)
                  return fail("int-to-fp before FPSR", width, fp_width,
                              is_signed, inputs[i], seed_status, status_before);
                uint32_t expected_status_value =
                    expected_to_status(expected, fp_width, inexact);
                if (status_after != expected_status_value)
                  return fail("int-to-fp after FPSR", width, fp_width,
                              is_signed, inputs[i], expected_status_value,
                              status_after);
                if (control_before != control)
                  return fail("int-to-fp before FPCR", width, fp_width,
                              is_signed, inputs[i], control, control_before);
                if (control_after != control)
                  return fail("int-to-fp after FPCR", width, fp_width,
                              is_signed, inputs[i], control, control_after);
              }
            }
          }
        }
      }
    }
  }
  return 0;
}

static int64_t maximum_exact_fp_input(int64_t maximum, unsigned fp_width) {
  if (fp_width == 64 || maximum == 0)
    return maximum;
  unsigned exponent = highest_bit((uint64_t)maximum);
  unsigned shift = exponent > 23U ? exponent - 23U : 0U;
  uint64_t step = UINT64_C(1) << shift;
  return (maximum / (int64_t)step) * (int64_t)step;
}

static int decode_fp(uint64_t bits, unsigned fp_width, int64_t *value,
                     unsigned *inexact) {
  unsigned fraction_bits = fp_width == 32 ? 23U : 52U;
  unsigned exponent_bits = fp_width == 32 ? 8U : 11U;
  int bias = fp_width == 32 ? 127 : 1023;
  uint64_t fraction_mask = (UINT64_C(1) << fraction_bits) - 1U;
  uint64_t exponent_mask = (UINT64_C(1) << exponent_bits) - 1U;
  unsigned negative = (unsigned)(bits >> (fp_width - 1U));
  unsigned exponent = (unsigned)(bits >> fraction_bits) & (unsigned)exponent_mask;
  uint64_t significand = bits & fraction_mask;
  if (exponent == exponent_mask)
    return 0;
  int power;
  if (exponent == 0) {
    power = 1 - bias - (int)fraction_bits;
  } else {
    significand |= UINT64_C(1) << fraction_bits;
    power = (int)exponent - bias - (int)fraction_bits;
  }

  uint64_t magnitude = 0;
  unsigned remainder_nonzero = 0;
  if (power >= 0) {
    if (power >= 64 || significand > (UINT64_MAX >> power))
      return 0;
    magnitude = significand << power;
  } else {
    unsigned shift = (unsigned)-power;
    if (shift >= 64) {
      remainder_nonzero = significand != 0;
    } else {
      magnitude = significand >> shift;
      remainder_nonzero = (significand & ((UINT64_C(1) << shift) - 1U)) != 0;
    }
  }
  *value = negative ? -(int64_t)magnitude : (int64_t)magnitude;
  *inexact = remainder_nonzero;
  return 1;
}

struct from_sample {
  uint64_t bits;
  uint32_t result;
  unsigned inexact;
};

static int append_from_sample(struct from_sample samples[8], unsigned *count,
                              uint64_t bits, unsigned width,
                              unsigned is_signed, unsigned fp_width) {
  int64_t value;
  unsigned inexact;
  if (!decode_fp(bits, fp_width, &value, &inexact))
    return 0;
  int64_t minimum = is_signed ? -(INT64_C(1) << (width - 1U)) : 0;
  int64_t maximum = is_signed ? (INT64_C(1) << (width - 1U)) - 1
                              : (int64_t)((UINT64_C(1) << width) - 1U);
  if (value < minimum || value > maximum)
    return 0;
  for (unsigned i = 0; i < *count; ++i)
    if (samples[i].bits == bits)
      return 1;
  samples[*count].bits = bits;
  samples[*count].result = (uint32_t)value & width_mask(width);
  samples[*count].inexact = inexact;
  ++*count;
  return 1;
}

static unsigned make_from_samples(unsigned width, unsigned is_signed,
                                  unsigned fp_width,
                                  struct from_sample samples[8]) {
  int64_t minimum = is_signed ? -(INT64_C(1) << (width - 1U)) : 0;
  int64_t maximum = is_signed ? (INT64_C(1) << (width - 1U)) - 1
                              : (int64_t)((UINT64_C(1) << width) - 1U);
  int64_t exact_maximum = maximum_exact_fp_input(maximum, fp_width);
  int64_t integer_candidates[4] = {minimum, -1, 0, exact_maximum};
  unsigned count = 0;
  for (unsigned i = 0; i < 4; ++i) {
    int64_t value = integer_candidates[i];
    if ((!is_signed && value < 0) || value < minimum || value > maximum)
      continue;
    unsigned ignored_inexact;
    uint64_t bits = encode_integer_fp(value, fp_width, 0, &ignored_inexact);
    if (ignored_inexact)
      continue;
    append_from_sample(samples, &count, bits, width, is_signed, fp_width);
  }

  if (width == 1) {
    uint64_t positive_fraction = fp_width == 32 ? UINT64_C(0x3f400000)
                                                 : UINT64_C(0x3fe8000000000000);
    append_from_sample(samples, &count, positive_fraction, width, is_signed,
                       fp_width);
    if (is_signed) {
      uint64_t negative_fraction = fp_width == 32 ? UINT64_C(0xbf400000)
                                                   : UINT64_C(0xbfe8000000000000);
      append_from_sample(samples, &count, negative_fraction, width, is_signed,
                         fp_width);
    }
  } else {
    uint64_t positive_fraction = fp_width == 32 ? UINT64_C(0x40700000)
                                                 : UINT64_C(0x400e000000000000);
    append_from_sample(samples, &count, positive_fraction, width, is_signed,
                       fp_width);
    if (is_signed) {
      uint64_t negative_fraction = fp_width == 32 ? UINT64_C(0xc0700000)
                                                   : UINT64_C(0xc00e000000000000);
      append_from_sample(samples, &count, negative_fraction, width, is_signed,
                         fp_width);
    }
  }
  return count;
}

static int check_from_fp(void) {
  for (unsigned precision = 0; precision < 3; ++precision) {
    for (unsigned fpcr_mode = 0; fpcr_mode < 4; ++fpcr_mode) {
      uint32_t control = precision_bits[precision] | fpcr_rounding_bits[fpcr_mode];
      for (unsigned fp_index = 0; fp_index < 2; ++fp_index) {
        unsigned fp_width = fp_index == 0 ? 32U : 64U;
        for (unsigned is_signed = 0; is_signed < 2; ++is_signed) {
          for (unsigned width_index = 0; width_index < 6; ++width_index) {
            unsigned width = widths[width_index];
            struct from_sample samples[8];
            unsigned sample_count = make_from_samples(width, is_signed,
                                                       fp_width, samples);
            for (unsigned i = 0; i < sample_count; ++i) {
              uint32_t result = ~0U, status_before = ~0U, status_after = ~0U;
              uint32_t control_before = ~0U, control_after = ~0U;
              uint32_t bits32 = (uint32_t)samples[i].bits;
              uint64_t bits64 = samples[i].bits;
              const void *input = fp_index == 0 ? (const void *)&bits32
                                                : (const void *)&bits64;
              set_environment(control);
              from_operations[fp_index][is_signed][width_index](
                  input, &result, &status_before, &status_after,
                  &control_before, &control_after);
              if (result != samples[i].result)
                return fail("fp-to-int result", width, fp_width, is_signed,
                            (uint32_t)samples[i].bits, samples[i].result,
                            result);
              if (status_before != seed_status)
                return fail("fp-to-int before FPSR", width, fp_width,
                            is_signed, (uint32_t)samples[i].bits, seed_status,
                            status_before);
              uint32_t expected_status_value =
                  expected_from_status(seed_status, samples[i].inexact);
              if (status_after != expected_status_value)
                return fail("fp-to-int after FPSR", width, fp_width,
                            is_signed, (uint32_t)samples[i].bits,
                            expected_status_value, status_after);
              if (control_before != control)
                return fail("fp-to-int before FPCR", width, fp_width,
                            is_signed, (uint32_t)samples[i].bits, control,
                            control_before);
              if (control_after != control)
                return fail("fp-to-int after FPCR", width, fp_width,
                            is_signed, (uint32_t)samples[i].bits, control,
                            control_after);
            }
          }
        }
      }
    }
  }
  return 0;
}

static int check_unused_cast(void) {
  const uint32_t input = UINT32_C(0x01000001);
  for (unsigned precision = 0; precision < 3; ++precision) {
    for (unsigned fpcr_mode = 0; fpcr_mode < 4; ++fpcr_mode) {
      uint32_t control = precision_bits[precision] | fpcr_rounding_bits[fpcr_mode];
      set_environment(control);
      raw_unused_to_unsigned_i31_f32_dynamic(input);
      unsigned ignored_inexact;
      uint64_t bits = expected_to_fp(input, 31, 0, 32,
                                     dynamic_oracle_modes[fpcr_mode],
                                     &ignored_inexact);
      uint32_t expected_status_value = expected_to_status(bits, 32,
                                                          ignored_inexact);
      uint32_t actual_status = read_status();
      uint32_t actual_control = read_control();
      if (actual_status != expected_status_value)
        return fail("unused strict cast FPSR", 31, 32, 0, input,
                    expected_status_value, actual_status);
      if (actual_control != control)
        return fail("unused strict cast FPCR", 31, 32, 0, input, control,
                    actual_control);
    }
  }
  return 0;
}

static int check_connected_graphs(void) {
  const uint32_t control = 0x70U;
  uint32_t status_before, status_after, control_before, control_after;
  uint32_t bits = 0;
  const uint32_t signed_input = 42;
  const uint32_t unsigned_input = 17;
  for (unsigned choose = 0; choose < 2; ++choose) {
    set_environment(control);
    raw_select_to_i7_f32(choose, signed_input, unsigned_input, &bits,
                         &status_before, &status_after, &control_before,
                         &control_after);
    unsigned ignored_inexact;
    int64_t value = choose ? unsigned_input : signed_input;
    uint64_t expected = encode_integer_fp(value, 32, choose ? 2U : 1U,
                                          &ignored_inexact);
    if (bits != (uint32_t)expected)
      return fail("connected select bits", 7, 32, choose, choose ? unsigned_input : signed_input,
                  (uint32_t)expected, bits);
    uint32_t expected_status_value = expected_to_status(expected, 32,
                                                        ignored_inexact);
    if (status_before != seed_status || status_after != expected_status_value)
      return fail("connected select FPSR", 7, 32, choose, choose ? unsigned_input : signed_input,
                  expected_status_value, status_after);
    if (control_before != control || control_after != control)
      return fail("connected select FPCR", 7, 32, choose, choose ? unsigned_input : signed_input,
                  control, control_after);
  }

  const uint32_t phi_input = UINT32_C(0x7f); /* signed i7 -1, unsigned i7 127 */
  for (unsigned choose = 0; choose < 2; ++choose) {
    set_environment(control);
    raw_phi_to_i7_f32(choose, phi_input, &bits, &status_before, &status_after,
                      &control_before, &control_after);
    int64_t value = choose ? 127 : -1;
    unsigned ignored_inexact;
    uint64_t expected = encode_integer_fp(value, 32, choose ? 2U : 3U,
                                          &ignored_inexact);
    if (bits != (uint32_t)expected)
      return fail("connected phi bits", 7, 32, choose, phi_input,
                  (uint32_t)expected, bits);
    uint32_t expected_status_value = expected_to_status(expected, 32,
                                                        ignored_inexact);
    if (status_before != seed_status || status_after != expected_status_value)
      return fail("connected phi FPSR", 7, 32, choose, phi_input,
                  expected_status_value, status_after);
    if (control_before != control || control_after != control)
      return fail("connected phi FPCR", 7, 32, choose, phi_input,
                  control, control_after);
  }

  uint32_t roundtrip_result = 0;
  set_environment(control);
  raw_roundtrip_signed_i7_f32(phi_input, &roundtrip_result, &status_before,
                              &status_after, &control_before, &control_after);
  unsigned ignored_inexact;
  uint64_t roundtrip_fp = encode_integer_fp(-1, 32, 0,
                                            &ignored_inexact);
  uint32_t roundtrip_before = expected_to_status(roundtrip_fp, 32,
                                                 ignored_inexact);
  if (roundtrip_result != UINT32_C(0x7f))
    return fail("connected roundtrip result", 7, 32, 1, phi_input,
                UINT32_C(0x7f), roundtrip_result);
  if (status_before != roundtrip_before ||
      status_after != expected_from_status(roundtrip_before, 0))
    return fail("connected roundtrip FPSR", 7, 32, 1, phi_input,
                expected_from_status(roundtrip_before, 0), status_after);
  if (control_before != control || control_after != control)
    return fail("connected roundtrip FPCR", 7, 32, 1, phi_input, control,
                control_after);
  return 0;
}

int main(void) {
  /* The raw i1 value 1 is the true value and sign-extends to -1. */
  if (narrow_value(1, 1, 1) != -1)
    return 1;
  if (check_to_fp())
    return 2;
  if (check_from_fp())
    return 3;
  if (check_unused_cast())
    return 4;
  if (check_connected_graphs())
    return 5;
  set_environment(0);
  return 0;
}
