typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
static volatile int positive = 16777217;
static volatile int minimum = (-2147483647 - 1);
static volatile F small = { .u = 1 };
static volatile D halfway = { .u = 0x3ff0000010000000ULL };
static volatile D maximum = { .u = 0x7fefffffffffffffULL };
__attribute__((noinline)) float to_float(int x) { return (float)x; }
__attribute__((noinline)) double to_double(int x) { return (double)x; }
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
  return 0;
}
