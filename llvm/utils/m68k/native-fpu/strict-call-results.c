volatile unsigned call_result_count, call_clobber_count;
extern float call_produce_sf(const unsigned *, unsigned);
extern int use_result_sf(const unsigned *, unsigned, unsigned *, unsigned *, unsigned);
extern int use_inline_sf(const unsigned *, unsigned, unsigned *, unsigned *, unsigned);
extern int use_indirect_sf(float (*)(const unsigned *, unsigned), const unsigned *,
                           unsigned, unsigned *, unsigned *, unsigned);
extern int use_result_df(const unsigned *, unsigned, unsigned *, unsigned *, unsigned);
extern int use_clobbered_sf(const unsigned *, unsigned, unsigned *, unsigned *, unsigned);
extern int use_two_results(const unsigned *, const unsigned *, unsigned *, unsigned *);
extern void use_loop_results(const unsigned *, unsigned *);
extern int use_pressure_sf(const unsigned *, unsigned, unsigned *, unsigned *,
                           unsigned, float, float, float, float, float, float, float);

static void set_control(unsigned value) {
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(value) : "memory");
}

int main(void) {
  const unsigned seed = 0x080040a0;
  const unsigned sf[][4] = {
    {0x3fff0000, 0x80000000, 0, 0x3f800000},
    {0x7fff0000, 0x80000100, 0, 0x7f800001},
    {0xffff0000, 0xc0000100, 0, 0xffc00001},
    {0x80000000, 0, 0, 0x80000000},
    {0x3f6a0000, 0x80000000, 0, 1}
  };
  const unsigned df[][5] = {
    {0x3fff0000, 0x80000000, 0, 0x3ff00000, 0},
    {0x7fff0000, 0x80000000, 0x800, 0x7ff00000, 1},
    {0xffff0000, 0xc0000000, 0x800, 0xfff80000, 1},
    {0x80000000, 0, 0, 0x80000000, 0},
    {0x3bcd0000, 0x80000000, 0, 0, 1}
  };
  for (unsigned mode = 0; mode != 4; ++mode) {
    unsigned control = mode << 4;
    unsigned after = (mode ^ 3) << 4;
    for (unsigned n = 0; n != sizeof(sf) / sizeof(sf[0]); ++n) {
      for (unsigned indirect = 0; indirect != 3; ++indirect) {
        unsigned bits, status;
        set_control(control);
        call_result_count = 0;
        unsigned raised;
        if (indirect == 2)
          raised = use_inline_sf(sf[n], seed, &bits, &status, after);
        else if (indirect)
          raised = use_indirect_sf(call_produce_sf, sf[n], seed, &bits, &status, after);
        else
          raised = use_result_sf(sf[n], seed, &bits, &status, after);
        unsigned expected_current = n == 1 ? 0x4000 : n == 2 ? 0x2000 : n == 4 ? 0x200 : 0;
        if ((raised & 0xff00) != expected_current) return 9;
        if (bits != sf[n][3] || status != seed || call_result_count != 1)
          return 1;
      }
      unsigned bits, status;
      set_control(control);
      call_result_count = call_clobber_count = 0;
      use_clobbered_sf(sf[n], seed, &bits, &status, after);
      if (bits != sf[n][3] || status != 0x20 || call_result_count != 1 ||
          call_clobber_count != 1)
        return 2;
    }
    for (unsigned n = 0; n != sizeof(df) / sizeof(df[0]); ++n) {
      unsigned bits[2], status;
      set_control(control);
      call_result_count = 0;
      unsigned raised = use_result_df(df[n], seed, bits, &status, after);
      unsigned expected_current = n == 1 ? 0x4000 : n == 2 ? 0x2000 : n == 4 ? 0x200 : 0;
      if ((raised & 0xff00) != expected_current) return 10;
      if (bits[0] != df[n][3] || bits[1] != df[n][4] || status != seed ||
          call_result_count != 1)
        return 3;
    }
    // A half-ulp extended result must use FPCR at the return boundary.
    unsigned half[3] = {0x3fff0000, 0x80000080, 0};
    unsigned bits, status;
    set_control(control);
    call_result_count = 0;
    use_result_sf(half, seed, &bits, &status, after);
    if (bits != (mode == 3 ? 0x3f800001u : 0x3f800000u) ||
        status != seed || call_result_count != 1)
      return 4;
unsigned half64[3] = {0x3fff0000, 0x80000000, 0x400};
unsigned bits64[2];
set_control(control);
use_result_df(half64, seed, bits64, &status, after);
if (bits64[0] != 0x3ff00000 || bits64[1] != (mode == 3) || status != seed)
  return 11;
    set_control(control);
    use_pressure_sf(sf[1], seed, &bits, &status, after,
                     1.0f, 2.0f, 3.0f, 4.0f, 5.0f, 6.0f, 7.0f);
    if (bits != sf[1][3] || status != seed)
      return 5;
  }
  unsigned two[3] = {0x40000000, 0x80000000, 0};
  unsigned bits[6], status;
  call_result_count = 0;
  if (use_two_results(sf[0], two, bits, &status) != 3 ||
      bits[0] != 0x3f800000 || bits[1] != 0x40000000 || status != 0x20 ||
      call_result_count != 2)
    return 6;
  unsigned images[9] = {0x3fff0000, 0x80000000, 0,
                        0x40000000, 0x80000000, 0,
                        0x40000000, 0xc0000000, 0};
  call_result_count = 0;
  use_loop_results(images, bits);
  const unsigned expected[6] = {0, 0x3f800000, 0x40000000,
                                 0x3f800000, 0x40000000, 0x40400000};
  for (unsigned i = 0; i != 6; ++i)
    if (bits[i] != expected[i])
      return 7;
  if (call_result_count != 3)
    return 8;
  return 0;
}
