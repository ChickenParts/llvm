volatile unsigned call_seen_bits[4], call_seen_status, call_seen_count;
extern int raw_call32(unsigned, unsigned, unsigned);
extern int raw_int_call32(unsigned);
extern int raw_roundtrip_call32(unsigned, unsigned, unsigned);
extern int raw_indirect_call32(unsigned, unsigned, unsigned,
                               int (*)(float, float));
extern int observe_call32(float, float);
extern int raw_call64(const unsigned *, const unsigned *, unsigned);
extern void capture_call_return64(unsigned, unsigned, unsigned, unsigned,
                                  unsigned *, unsigned *);

static void reset(unsigned control) {
  unsigned status = 0x20; /* Existing accrued underflow must survive. */
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr"
                   :: "d"(control), "d"(status) : "memory");
}

static unsigned status(void) {
  unsigned result;
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(result) :: "memory");
  return result;
}

int main(void) {
  unsigned snan64[2] = {0x7ff00000, 1}, one64[2] = {0x3ff00000, 0};
  unsigned modes[4] = {0, 0x10, 0x20, 0x30};
  for (unsigned mode = 0; mode != 4; ++mode) {
    reset(modes[mode]);
    unsigned rounded = mode == 3 ? 0x4b800001 : 0x4b800000;
    if (raw_int_call32(16777217) || call_seen_bits[0] != rounded ||
        call_seen_bits[1] != rounded ||
        (call_seen_status & 0xfff8) != 0x228)
      return 8;
    if ((status() & 0xfff8) != 0x228)
      return 9;
    for (unsigned pick = 0; pick != 2; ++pick) {
      reset(modes[mode]);
      if (raw_roundtrip_call32(16777217, 0x7f800001, pick) ||
          call_seen_bits[0] != (pick ? rounded : 0x7f800001u) ||
          call_seen_bits[1] != 0x7f800001u ||
          (call_seen_status & 0xfff8) != 0x228)
        return 10;
      for (unsigned indirect = 0; indirect != 2; ++indirect) {
        reset(modes[mode]);
        int result = indirect
            ? raw_indirect_call32(0x7f800001, 0x3f800000, pick,
                                  observe_call32)
            : raw_call32(0x7f800001, 0x3f800000, pick);
        if (result || call_seen_status != 0x20 ||
            call_seen_bits[0] != (pick ? 0x7f800001u : 0x3f800000u) ||
            call_seen_bits[1] != 0x7f800001u)
          return 1;
        if ((status() & 0xfff8) != (pick ? 0x40a0u : 0x20u))
          return 2;
      }
      reset(modes[mode]);
      if (raw_call64(snan64, one64, pick) || call_seen_status != 0x20 ||
          call_seen_bits[0] != (pick ? snan64[0] : one64[0]) ||
          call_seen_bits[1] != (pick ? 1u : 0u) ||
          call_seen_bits[2] != snan64[0] || call_seen_bits[3] != 1)
        return 3;
      if ((status() & 0xfff8) != (pick ? 0x40a0u : 0x20u))
        return 4;
    }
    for (unsigned nan = 0; nan != 2; ++nan) {
      unsigned out[2], flags;
      unsigned ah = nan ? 0x7ff00000 : 0x3fe00000;
      unsigned al = nan ? 1 : 0;
      unsigned rh = nan ? 0x7ff80000 : 0x3ff80000;
      unsigned expected = nan ? 0x40a0 : 0x20;
      reset(modes[mode]);
      capture_call_return64(ah, al, one64[0], 0, out, &flags);
      if (call_seen_count != 2 || call_seen_bits[0] != rh ||
          call_seen_bits[1] != al || call_seen_bits[2] != ah ||
          call_seen_bits[3] != al || out[0] != rh || out[1] != al)
        return 5;
      if ((call_seen_status & 0xfff8) != expected ||
          (flags & 0xfff8) != expected)
        return 6;
      unsigned control;
      __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(control) :: "memory");
      if (control != modes[mode])
        return 7;
    }
  }
  return 0;
}
