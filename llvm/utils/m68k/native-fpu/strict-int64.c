#include <stdint.h>
#include <stdio.h>
#include "strict-int64-vectors.h"

typedef void (*to_operation)(uint64_t, void *, unsigned *);
typedef void (*from_operation)(const void *, uint64_t *, unsigned *, unsigned *);
typedef void (*argument_operation)(uint64_t);
typedef void (*return_operation)(uint64_t, unsigned [3], unsigned *);

#define DECLARE_TO(SIGN, WIDTH, MODE) \
  extern void raw_i64_##SIGN##_##WIDTH##_##MODE(uint64_t, void *, unsigned *)
#define DECLARE_FROM(WIDTH, SIGN) \
  extern void raw_##WIDTH##_to_##SIGN##_i64(const void *, uint64_t *, unsigned *, unsigned *)
#define DECLARE_ARGS(SIGN, WIDTH) \
  extern void raw_call_##SIGN##_##WIDTH(uint64_t); \
  extern void observe_return_##SIGN##_##WIDTH(uint64_t, unsigned [3], unsigned *)

#define DECLARE_TO_MODES(SIGN, WIDTH) \
  DECLARE_TO(SIGN, WIDTH, dynamic); \
  DECLARE_TO(SIGN, WIDTH, nearest); \
  DECLARE_TO(SIGN, WIDTH, zero); \
  DECLARE_TO(SIGN, WIDTH, up); \
  DECLARE_TO(SIGN, WIDTH, down); \
  DECLARE_TO(SIGN, WIDTH, away)
DECLARE_TO_MODES(unsigned, f32);
DECLARE_TO_MODES(unsigned, f64);
DECLARE_TO_MODES(signed, f32);
DECLARE_TO_MODES(signed, f64);
DECLARE_FROM(f32, signed);
DECLARE_FROM(f32, unsigned);
DECLARE_FROM(f64, signed);
DECLARE_FROM(f64, unsigned);
DECLARE_ARGS(unsigned, f32);
DECLARE_ARGS(unsigned, f64);
DECLARE_ARGS(signed, f32);
DECLARE_ARGS(signed, f64);

extern void raw_unused_unsigned_f64(uint64_t);
extern void raw_roundtrip_signed_f32(uint64_t, uint64_t *, unsigned *, unsigned *);
extern void raw_roundtrip_unsigned_f64(uint64_t, uint64_t *, unsigned *, unsigned *);
extern void raw_select_i64_f32(unsigned, uint64_t, uint64_t, uint32_t *, unsigned *);
extern void raw_phi_i64_f64(unsigned, uint64_t, uint64_t *, unsigned *);

volatile uint64_t strict_i64_argument_bits;
volatile unsigned strict_i64_argument_status;
volatile unsigned strict_i64_argument_calls;

static const to_operation to_operations[2][2][6] = {
    {
        {raw_i64_unsigned_f32_dynamic, raw_i64_unsigned_f32_nearest,
         raw_i64_unsigned_f32_zero, raw_i64_unsigned_f32_up,
         raw_i64_unsigned_f32_down, raw_i64_unsigned_f32_away},
        {raw_i64_unsigned_f64_dynamic, raw_i64_unsigned_f64_nearest,
         raw_i64_unsigned_f64_zero, raw_i64_unsigned_f64_up,
         raw_i64_unsigned_f64_down, raw_i64_unsigned_f64_away},
    },
    {
        {raw_i64_signed_f32_dynamic, raw_i64_signed_f32_nearest,
         raw_i64_signed_f32_zero, raw_i64_signed_f32_up,
         raw_i64_signed_f32_down, raw_i64_signed_f32_away},
        {raw_i64_signed_f64_dynamic, raw_i64_signed_f64_nearest,
         raw_i64_signed_f64_zero, raw_i64_signed_f64_up,
         raw_i64_signed_f64_down, raw_i64_signed_f64_away},
    },
};

static const from_operation from_operations[2][2] = {
    {raw_f32_to_signed_i64, raw_f32_to_unsigned_i64},
    {raw_f64_to_signed_i64, raw_f64_to_unsigned_i64},
};

static const argument_operation argument_operations[2][2] = {
    {raw_call_unsigned_f32, raw_call_unsigned_f64},
    {raw_call_signed_f32, raw_call_signed_f64},
};

static const return_operation return_operations[2][2] = {
    {observe_return_unsigned_f32, observe_return_unsigned_f64},
    {observe_return_signed_f32, observe_return_signed_f64},
};

static const unsigned seed_status = 0x015a55a0U;
static const unsigned precision_bits[3] = {0x00U, 0x40U, 0x80U};
static const unsigned fpcr_rounding_modes[4] = {0x00U, 0x10U, 0x20U, 0x30U};
/* FPCR modes map through LLVM RoundingMode and oracle values {1, 0, 3, 2}. */
static const unsigned fpcr_to_llvm_rounding[4] = {1U, 0U, 3U, 2U};
static const unsigned metadata_oracle_modes[6] = {0U, 1U, 0U, 2U, 3U, 4U};

static void environment(unsigned control, unsigned status) {
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                   : : "d"(control), "d"(status) : "memory");
}

static void read_control(unsigned *control) {
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(*control) : : "memory");
}

static void read_status(unsigned *status) {
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(*status) : : "memory");
}

static unsigned expected_to_status(uint64_t bits, unsigned width,
                                   unsigned inexact) {
  uint64_t sign_bit = UINT64_C(1) << (width - 1);
  unsigned cc = bits == 0 ? 0x04000000U : (bits & sign_bit) ? 0x08000000U : 0;
  return (seed_status & 0xf0ff00ffU) | cc | (inexact ? 0x208U : 0U);
}

static unsigned expected_from_status(unsigned flags) {
  unsigned current = flags == 1 ? 0x0200U :
                     flags == 2 ? 0x2000U :
                     flags == 4 ? 0x4000U : 0U;
  unsigned accrued_inexact = flags == 1 ? 0x8U : 0U;
  return (seed_status & 0xffff00ffU) | current | accrued_inexact;
}

static int fail(const char *what, unsigned index, uint64_t expected,
                uint64_t actual) {
  fprintf(stderr, "%s at %u: expected 0x%016llx, got 0x%016llx\n", what,
          index, (unsigned long long)expected, (unsigned long long)actual);
  return 1;
}

static const typeof(int64_to_vectors[0]) *find_to_vector(uint64_t input,
                                                           unsigned width,
                                                           unsigned mode,
                                                           unsigned is_signed) {
  unsigned count = sizeof(int64_to_vectors) / sizeof(int64_to_vectors[0]);
  for (unsigned i = 0; i < count; ++i) {
    const typeof(int64_to_vectors[0]) *v = &int64_to_vectors[i];
    if (v->input == input && v->width == width && v->mode == mode &&
        v->is_signed == is_signed)
      return v;
  }
  return 0;
}

static void expected_extended_image(uint64_t bits, unsigned width,
                                    unsigned image[3]) {
  unsigned fraction = width == 32 ? 23U : 52U;
  unsigned bias = width == 32 ? 127U : 1023U;
  uint64_t fraction_mask = (UINT64_C(1) << fraction) - 1;
  unsigned exponent = (unsigned)(bits >> fraction) &
                      (width == 32 ? 0xffU : 0x7ffU);
  uint64_t significand = bits & fraction_mask;
  if (exponent == 0 && significand == 0) {
    image[0] = image[1] = image[2] = 0;
    return;
  }
  significand |= UINT64_C(1) << fraction;
  significand <<= 63U - fraction;
  unsigned sign = (unsigned)(bits >> (width - 1));
  image[0] = (sign << 31) | ((exponent - bias + 16383U) << 16);
  image[1] = (unsigned)(significand >> 32);
  image[2] = (unsigned)significand;
}

static int check_to_vectors(void) {
  unsigned count = sizeof(int64_to_vectors) / sizeof(int64_to_vectors[0]);
  for (unsigned precision = 0; precision < 3; ++precision) {
    for (unsigned fpcr_mode = 0; fpcr_mode < 4; ++fpcr_mode) {
      unsigned control = precision_bits[precision] | fpcr_rounding_modes[fpcr_mode];
      for (unsigned metadata = 0; metadata < 6; ++metadata) {
        unsigned oracle_mode = metadata == 0
                                   ? fpcr_to_llvm_rounding[fpcr_mode]
                                   : metadata_oracle_modes[metadata];
        for (unsigned i = 0; i < count; ++i) {
          const typeof(int64_to_vectors[0]) *v = &int64_to_vectors[i];
          if (v->mode != oracle_mode)
            continue;
          unsigned width_index = v->width == 32 ? 0U : 1U;
          unsigned status = ~0U, actual_control;
          uint32_t bits32 = 0;
          uint64_t bits64 = 0;
          void *out = v->width == 32 ? (void *)&bits32 : (void *)&bits64;
          environment(control, seed_status);
          to_operations[v->is_signed][width_index][metadata](v->input, out,
                                                             &status);
          read_control(&actual_control);
          uint64_t actual_bits = v->width == 32 ? bits32 : bits64;
          if (actual_bits != v->bits)
            return fail("int64-to-fp bits", i, v->bits, actual_bits);
          unsigned expected_status_value = expected_to_status(
              v->bits, v->width, v->inexact);
          if (status != expected_status_value)
            return fail("int64-to-fp FPSR", i, expected_status_value, status);
          if (actual_control != control)
            return fail("int64-to-fp FPCR", i, control, actual_control);
        }
      }
    }
  }
  return 0;
}

static int check_from_vectors(void) {
  unsigned count = sizeof(int64_from_vectors) / sizeof(int64_from_vectors[0]);
  for (unsigned precision = 0; precision < 3; ++precision) {
    for (unsigned fpcr_mode = 0; fpcr_mode < 4; ++fpcr_mode) {
      unsigned control = precision_bits[precision] | fpcr_rounding_modes[fpcr_mode];
      for (unsigned i = 0; i < count; ++i) {
        const typeof(int64_from_vectors[0]) *v = &int64_from_vectors[i];
        unsigned width_index = v->width == 32 ? 0U : 1U;
        uint32_t bits32 = (uint32_t)v->bits;
        uint64_t bits64 = v->bits;
        const void *input = v->width == 32 ? (const void *)&bits32
                                           : (const void *)&bits64;
        uint64_t result = UINT64_MAX;
        unsigned before = ~0U, after = ~0U, actual_control;
        environment(control, seed_status);
        from_operations[width_index][v->is_unsigned](input, &result, &before,
                                                       &after);
        read_control(&actual_control);
        if (result != v->result)
          return fail("fp-to-int64 bits", i, v->result, result);
        if (before != seed_status)
          return fail("fp-to-int64 before FPSR", i, seed_status, before);
        unsigned expected_status_value = expected_from_status(v->flags);
        if (after != expected_status_value)
          return fail("fp-to-int64 after FPSR", i, expected_status_value,
                      after);
        if (actual_control != control)
          return fail("fp-to-int64 FPCR", i, control, actual_control);
      }
    }
  }
  return 0;
}

static int check_argument_and_return_abis(void) {
  const uint64_t signed_input = UINT64_C(0x8000000000000001);
  const uint64_t unsigned_input = UINT64_MAX;
  for (unsigned precision = 0; precision < 3; ++precision) {
    unsigned control = precision_bits[precision];
    for (unsigned is_signed = 0; is_signed < 2; ++is_signed) {
      uint64_t input = is_signed ? signed_input : unsigned_input;
      for (unsigned width_index = 0; width_index < 2; ++width_index) {
        unsigned width = width_index == 0 ? 32U : 64U;
        const typeof(int64_to_vectors[0]) *v =
            find_to_vector(input, width, 1, is_signed);
        if (!v)
          return fail("missing ABI oracle row", width, input, 0);

        unsigned status = ~0U, actual_control;
        strict_i64_argument_bits = UINT64_MAX;
        strict_i64_argument_status = ~0U;
        strict_i64_argument_calls = 0;
        environment(control, seed_status);
        argument_operations[is_signed][width_index](input);
        read_control(&actual_control);
        if (strict_i64_argument_calls != 1)
          return fail("FP argument call count", width,
                      UINT64_C(1), strict_i64_argument_calls);
        if (strict_i64_argument_bits != v->bits)
          return fail("FP argument stack bits", width, v->bits,
                      strict_i64_argument_bits);
        unsigned expected_status_value = expected_to_status(
            v->bits, width, v->inexact);
        if (strict_i64_argument_status != expected_status_value)
          return fail("FP argument FPSR", width, expected_status_value,
                      strict_i64_argument_status);
        if (actual_control != control)
          return fail("FP argument FPCR", width, control, actual_control);

        unsigned image[3] = {0, 0, 0}, expected_image[3], return_status = ~0U;
        environment(control, seed_status);
        return_operations[is_signed][width_index](input, image,
                                                   &return_status);
        read_control(&actual_control);
        expected_extended_image(v->bits, width, expected_image);
        if ((image[0] >> 16) != (expected_image[0] >> 16))
          return fail("FP0 return sign/exponent", width,
                      expected_image[0] >> 16, image[0] >> 16);
        for (unsigned word = 1; word < 3; ++word)
          if (image[word] != expected_image[word])
            return fail("FP0 return image", width * 4 + word,
                        expected_image[word], image[word]);
        if (return_status != expected_status_value)
          return fail("FP0 return FPSR", width, expected_status_value,
                      return_status);
        if (actual_control != control)
          return fail("FP0 return FPCR", width, control, actual_control);
      }
    }
  }
  return 0;
}

static int check_dynamic_unused(void) {
  const uint64_t input = UINT64_C(0x0020000000000001);
  for (unsigned precision = 0; precision < 3; ++precision) {
    for (unsigned fpcr_mode = 0; fpcr_mode < 4; ++fpcr_mode) {
      unsigned control = precision_bits[precision] | fpcr_rounding_modes[fpcr_mode];
      unsigned oracle_mode = fpcr_to_llvm_rounding[fpcr_mode];
      const typeof(int64_to_vectors[0]) *v =
          find_to_vector(input, 64, oracle_mode, 0);
      if (!v)
        return fail("missing unused-conversion oracle row", fpcr_mode, input,
                    0);
      environment(control, seed_status);
      raw_unused_unsigned_f64(input);
      unsigned actual_status, actual_control;
      read_status(&actual_status);
      read_control(&actual_control);
      unsigned expected_status_value = expected_to_status(
          v->bits, v->width, v->inexact);
      if (actual_status != expected_status_value)
        return fail("unused conversion FPSR", fpcr_mode,
                    expected_status_value, actual_status);
      if (actual_control != control)
        return fail("unused conversion FPCR", fpcr_mode, control,
                    actual_control);
    }
  }
  return 0;
}

static int check_connected_conversions(void) {
  const uint64_t signed_input = UINT64_C(0x0000000001000001);
  const uint64_t unsigned_input = UINT64_C(0x0020000000000001);
  const typeof(int64_to_vectors[0]) *single =
      find_to_vector(signed_input, 32, 1, 1);
  const typeof(int64_to_vectors[0]) *double_vector =
      find_to_vector(unsigned_input, 64, 1, 0);
  if (!single || !double_vector)
    return fail("missing roundtrip oracle row", 0, 1, 0);

  unsigned control = 0x00U;
  uint64_t result = 0;
  unsigned before = 0, after = 0, actual_control;
  environment(control, seed_status);
  raw_roundtrip_signed_f32(signed_input, &result, &before, &after);
  read_control(&actual_control);
  uint64_t expected_single = UINT64_C(0x0000000001000000);
  if (result != expected_single)
    return fail("connected signed f32 result", 0, expected_single, result);
  unsigned expected_before = expected_to_status(single->bits, 32,
                                                  single->inexact);
  if (before != expected_before)
    return fail("connected signed f32 before FPSR", 0, expected_before,
                before);
  unsigned expected_after = expected_before & 0xffff00ffU;
  if (after != expected_after)
    return fail("connected signed f32 after FPSR", 0, expected_after, after);
  if (actual_control != control)
    return fail("connected signed f32 FPCR", 0, control, actual_control);

  result = 0;
  before = after = 0;
  environment(control, seed_status);
  raw_roundtrip_unsigned_f64(unsigned_input, &result, &before, &after);
  read_control(&actual_control);
  uint64_t expected_double = UINT64_C(0x0020000000000000);
  if (result != expected_double)
    return fail("connected unsigned f64 result", 0, expected_double, result);
  expected_before = expected_to_status(double_vector->bits, 64,
                                       double_vector->inexact);
  if (before != expected_before)
    return fail("connected unsigned f64 before FPSR", 0, expected_before,
                before);
  expected_after = expected_before & 0xffff00ffU;
  if (after != expected_after)
    return fail("connected unsigned f64 after FPSR", 0, expected_after,
                after);
  if (actual_control != control)
    return fail("connected unsigned f64 FPCR", 0, control, actual_control);
  return 0;
}

static int check_select_phi_graphs(void) {
  const uint64_t selected_signed = UINT64_C(0x0000000000000010);
  const uint64_t selected_unsigned = UINT64_C(0x0000000001000001);
  const typeof(int64_to_vectors[0]) *unsigned_up =
      find_to_vector(selected_unsigned, 32, 2, 0);
  if (!unsigned_up)
    return fail("missing select oracle row", 0, selected_unsigned, 0);
  unsigned control = 0x00U, status = 0, actual_control;
  uint32_t result32 = 0;
  for (unsigned choose = 0; choose < 2; ++choose) {
    environment(control, seed_status);
    raw_select_i64_f32(choose, selected_signed, selected_unsigned,
                       &result32, &status);
    read_control(&actual_control);
    const typeof(int64_to_vectors[0]) *expected =
        choose ? unsigned_up : find_to_vector(selected_signed, 32, 1, 1);
    if (!expected)
      return fail("missing select signed oracle row", choose,
                  selected_signed, 0);
    if (result32 != (uint32_t)expected->bits)
      return fail("selected f32 bits", choose, (uint32_t)expected->bits,
                  result32);
    unsigned expected_status_value = expected_to_status(
        unsigned_up->bits, 32, unsigned_up->inexact);
    if (status != expected_status_value)
      return fail("select f32 FPSR", choose, expected_status_value, status);
    if (actual_control != control)
      return fail("select f32 FPCR", choose, control, actual_control);
  }

  const uint64_t phi_input = UINT64_C(0x0020000000000001);
  const typeof(int64_to_vectors[0]) *phi_down =
      find_to_vector(phi_input, 64, 3, 1);
  const typeof(int64_to_vectors[0]) *phi_up =
      find_to_vector(phi_input, 64, 2, 0);
  if (!phi_down || !phi_up)
    return fail("missing phi oracle row", 0, phi_input, 0);
  uint64_t result64 = 0;
  for (unsigned choose = 0; choose < 2; ++choose) {
    environment(control, seed_status);
    raw_phi_i64_f64(choose, phi_input, &result64, &status);
    read_control(&actual_control);
    const typeof(int64_to_vectors[0]) *expected = choose ? phi_up : phi_down;
    if (result64 != expected->bits)
      return fail("phi f64 bits", choose, expected->bits, result64);
    unsigned expected_status_value = expected_to_status(
        expected->bits, 64, expected->inexact);
    if (status != expected_status_value)
      return fail("phi f64 FPSR", choose, expected_status_value, status);
    if (actual_control != control)
      return fail("phi f64 FPCR", choose, control, actual_control);
  }
  return 0;
}

int main(void) {
  if (check_to_vectors())
    return 1;
  if (check_from_vectors())
    return 2;
  if (check_argument_and_return_abis())
    return 3;
  if (check_dynamic_unused())
    return 4;
  if (check_connected_conversions())
    return 5;
  if (check_select_phi_graphs())
    return 6;
  environment(0, 0);
  return 0;
}
