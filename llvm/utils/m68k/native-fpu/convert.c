typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
static volatile int positive = 16777217;
static volatile unsigned umax = 0xffffffffU, uzero = 0, utie = 16777217U;
static volatile double dpos = 12345.75, dneg = -12345.75;
static volatile double dmax = 4294967295.0, dmin = -2147483648.0;
static volatile double dfraction = -0.75;
static volatile double dbelow = 0.999, dshift20 = 1048577.5;
static volatile double dshift21 = 2097151.75, dlimit = 2147483647.75;
static volatile float fpos = 127.75f, fneg = -127.75f, fmax = 4294967040.0f;
static volatile int minimum = (-2147483647 - 1);
static volatile F small = { .u = 1 };
static volatile D halfway = { .u = 0x3ff0000010000000ULL };
static volatile D maximum = { .u = 0x7fefffffffffffffULL };
__attribute__((noinline)) float to_float(int x) { return (float)x; }
__attribute__((noinline)) double to_double(int x) { return (double)x; }
__attribute__((noinline)) float uto_float(unsigned x) { return (float)x; }
__attribute__((noinline)) double uto_double(unsigned x) { return (double)x; }
__attribute__((noinline)) int double_to_i(double x) { return (int)x; }
__attribute__((noinline)) unsigned double_to_u(double x) { return (unsigned)x; }
__attribute__((noinline)) int float_to_i(float x) { return (int)x; }
__attribute__((noinline)) unsigned float_to_u(float x) { return (unsigned)x; }
__attribute__((noinline)) double widen(float x) { return (double)x; }
__attribute__((noinline)) float narrow(double x) { return (float)x; }
int main(void) {
  F f; D d;
  f.f = to_float(positive); if (f.u != 0x4b800000) return 1;
  d.f = to_double(positive); if (d.u != 0x4170000010000000ULL) return 2;
  f.f = to_float(minimum); if (f.u != 0xcf000000) return 3;
  d.f = to_double(minimum); if (d.u != 0xc1e0000000000000ULL) return 4;
  unsigned mode = 0x30, status;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  f.f = to_float(positive);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  if (f.u != 0x4b800001) return 5;
  if (!(status & 8)) return 6;
  d.f = widen(small.f); if (d.u != 0x36a0000000000000ULL) return 7;
  f.f = narrow(halfway.f); if (f.u != 0x3f800000) return 8;
  mode = 0x30;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  f.f = narrow(halfway.f);
  mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  if (f.u != 0x3f800001) return 9;
  f.f = narrow(maximum.f); volatile unsigned bits = f.u;
  if (bits != 0x7f800000) return 10;
  d.f = uto_double(umax); if (d.u != 0x41efffffffe00000ULL) return 11;
  f.f = uto_float(umax); if (f.u != 0x4f800000) return 12;
  mode = 0x20;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  d.f = uto_double(uzero);
  if (d.u != 0) return 13;
  mode = 0x30;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  status = 0;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
  f.f = uto_float(utie);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  if (f.u != 0x4b800001 || !(status & 8)) return 14;
  mode = 0x30;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  if (double_to_i(dpos) != 12345 || double_to_i(dneg) != -12345 ||
      double_to_i(dmin) != (-2147483647 - 1) ||
      double_to_u(dmax) != 0xffffffffU || double_to_u(dfraction) != 0 ||
      float_to_i(fpos) != 127 || float_to_i(fneg) != -127 ||
      float_to_u(fmax) != 4294967040U) return 15;
  __asm__ volatile("fmove.l %%fpcr, %0" : "=d"(status) :: "memory");
  mode = 0;
  __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
  if (status != 0x30) return 16;
  if (double_to_i(dbelow) != 0 || double_to_i(dshift20) != 1048577 ||
      double_to_i(dshift21) != 2097151 || double_to_i(dlimit) != 2147483647)
    return 17;
  return 0;
}
