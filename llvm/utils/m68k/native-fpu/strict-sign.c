#include <stdint.h>
typedef void (*operation)(const void *, const void *, void *, unsigned *, unsigned *);
extern void sign_neg32(const void *, const void *, void *, unsigned *, unsigned *);
extern void sign_abs32(const void *, const void *, void *, unsigned *, unsigned *);
extern void sign_copy32(const void *, const void *, void *, unsigned *, unsigned *);
extern void sign_neg64(const void *, const void *, void *, unsigned *, unsigned *);
extern void sign_abs64(const void *, const void *, void *, unsigned *, unsigned *);
extern void sign_copy64(const void *, const void *, void *, unsigned *, unsigned *);
extern void observe_quiet32(unsigned, const void *, unsigned *, unsigned *);
extern void observe_quiet64(unsigned, const void *, unsigned *, unsigned *);
extern void observe_quiet_nan64(const void *, const void *, unsigned *, unsigned *);
extern void sign_loop32(const unsigned *, unsigned *);
extern void sign_phi64(unsigned, const void *, const void *, void *, unsigned *);
volatile unsigned sign_calls, sign_seen_status;
volatile uint64_t sign_seen_bits;
static operation ops32[] = {sign_neg32, sign_abs32, sign_copy32};
static operation ops64[] = {sign_neg64, sign_abs64, sign_copy64};
// Literal positive/negative representations keep the expected results
// independent of the compiler's sign-mask implementation.
static const struct {
  unsigned p32, n32;
  uint64_t p64, n64;
  unsigned current;
} vectors[] = {
  {0x00000000, 0x80000000, UINT64_C(0x0000000000000000), UINT64_C(0x8000000000000000), 0},
  {0x3f800000, 0xbf800000, UINT64_C(0x3ff0000000000000), UINT64_C(0xbff0000000000000), 0},
  {0x3fe00000, 0xbfe00000, UINT64_C(0x3ffc000000000000), UINT64_C(0xbffc000000000000), 0x200},
  {0x00000001, 0x80000001, UINT64_C(0x0000000000000001), UINT64_C(0x8000000000000001), 0x200},
  {0x007fffff, 0x807fffff, UINT64_C(0x000fffffffffffff), UINT64_C(0x800fffffffffffff), 0x200},
  {0x00800000, 0x80800000, UINT64_C(0x0010000000000000), UINT64_C(0x8010000000000000), 0x200},
  {0x7f7fffff, 0xff7fffff, UINT64_C(0x7fefffffffffffff), UINT64_C(0xffefffffffffffff), 0x2000},
  {0x7f800000, 0xff800000, UINT64_C(0x7ff0000000000000), UINT64_C(0xfff0000000000000), 0x2000},
  {0x7fc00001, 0xffc00001, UINT64_C(0x7ff8000000000001), UINT64_C(0xfff8000000000001), 0x2000},
  {0x7f800001, 0xff800001, UINT64_C(0x7ff0000000000001), UINT64_C(0xfff0000000000001), 0x4000},
  {0x7fffffff, 0xffffffff, UINT64_C(0x7fffffffffffffff), UINT64_C(0xffffffffffffffff), 0x2000}
};
static const unsigned signs32[] = {0, 0x80000000, 0x7f800001, 0xff800001, 0x7fc01234, 0xffc01234};
static const uint64_t signs64[] = {0, UINT64_C(0x8000000000000000), UINT64_C(0x7ff0000000000001), UINT64_C(0xfff0000000000001), UINT64_C(0x7ff8123456789abc), UINT64_C(0xfff8123456789abc)};
static void environment(unsigned control, unsigned status) {
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" : : "d"(control), "d"(status) : "memory");
}
int main(void) {
  const unsigned seed = 0x015a55a0;
  for (unsigned precision = 0; precision < 3; ++precision)
    for (unsigned mode = 0; mode < 4; ++mode)
      for (unsigned i = 0; i < sizeof(vectors) / sizeof(vectors[0]); ++i)
        for (unsigned negative = 0; negative < 2; ++negative)
          for (unsigned sign = 0; sign < 6; ++sign)
            for (unsigned op = 0; op < 3; ++op) {
              unsigned control = (precision << 6) | (mode << 4), before, after, actual_control;
              unsigned value32 = negative ? vectors[i].n32 : vectors[i].p32, result32;
              uint64_t value64 = negative ? vectors[i].n64 : vectors[i].p64, result64;
              unsigned result_negative = op == 0 ? !negative : op == 1 ? 0 : sign & 1;
              unsigned expected32 = result_negative ? vectors[i].n32 : vectors[i].p32;
              uint64_t expected64 = result_negative ? vectors[i].n64 : vectors[i].p64;
              unsigned expected_after = (seed & 0xffff00ffU) | vectors[i].current | (vectors[i].current == 0x200 ? 8 : 0);
              sign_calls = 0;
              environment(control, seed);
              ops32[op](&value32, &signs32[sign], &result32, &before, &after);
              __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(actual_control) : : "memory");
              if (result32 != expected32 || before != seed || after != expected_after || actual_control != control) return 1;
              if (sign_calls != 1 || sign_seen_status != seed || (unsigned)sign_seen_bits != expected32) return 2;
              sign_calls = 0;
              environment(control, seed);
              ops64[op](&value64, &signs64[sign], &result64, &before, &after);
              __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(actual_control) : : "memory");
              if (result64 != expected64 || before != seed || after != expected_after || actual_control != control) return 3;
              if (sign_calls != 1 || sign_seen_status != seed || sign_seen_bits != expected64) return 4;
            }
  for (unsigned sign = 0; sign < 6; ++sign) {
    unsigned image[3] = {0}, status;
    environment(0x70, seed);
    observe_quiet32(1, &signs32[sign], image, &status);
    if ((image[0] >> 16) != ((sign & 1) ? 0xbfff : 0x3fff) || image[1] != 0x80000000 || image[2] || status != 0x005a00a0) return 5;
    environment(0x70, seed);
    observe_quiet64(1, &signs64[sign], image, &status);
    if ((image[0] >> 16) != ((sign & 1) ? 0xbfff : 0x3fff) || image[1] != 0x80000000 || image[2] || status != 0x005a00a0) return 6;
    for (unsigned quiet = 0; quiet < 2; ++quiet) {
      unsigned magnitude = quiet ? 0x7fc00001 : 0x7f800001;
      environment(0x70, seed);
      observe_quiet_nan64(&magnitude, &signs64[sign], image, &status);
      if ((image[0] >> 16) != ((sign & 1) ? 0xffff : 0x7fff) || image[1] != 0xc0000100 || image[2] || status != (quiet ? 0x015a00a0 : 0x015a40a0)) return 9;
    }
  }
  unsigned values[3] = {0x7f800001, 0xffc01234, 0x80000000}, outputs[3];
  environment(0x70, seed);
  sign_loop32(values, outputs);
  if (outputs[0] != 0xff800001 || outputs[1] != 0x7fc01234 || outputs[2] != 0) return 7;
  for (unsigned choose = 0; choose < 2; ++choose) {
    uint64_t value = UINT64_C(0xfff0000000000001), output;
    unsigned status;
    environment(0x70, seed);
    sign_phi64(choose, &value, &signs64[3], &output, &status);
    if (output != (choose ? UINT64_C(0xfff0000000000001) : UINT64_C(0x7ff0000000000001)) || status != seed) return 8;
  }
  environment(0, 0);
  return 0;
}
