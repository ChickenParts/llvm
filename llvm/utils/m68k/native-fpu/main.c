typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
extern float addf(float, float), subf(float, float);
extern double addd(double, double), subd(double, double);
static volatile F fa = { .u = 0x3fc00000 }, fb = { .u = 0x40100000 };
static volatile D da = { .u = 0x3ff8000000000000ULL }, db = { .u = 0x4002000000000000ULL };
extern int oracle_addf(void);
extern double oracle_identity(double);
int main(void) {
  F f; D d;
  f.f = addf(fa.f, fb.f); if (f.u != 0x40700000) return 1;
  f.f = subf(fa.f, fb.f); if (f.u != 0xbf400000) return 2;
  d.f = addd(da.f, db.f); if (d.u != 0x400e000000000000ULL) return 3;
  d.f = subd(da.f, db.f); if (d.u != 0xbfe8000000000000ULL) return 4;
  if (oracle_addf()) return 5;
  d.f = oracle_identity(da.f); if (d.u != 0x3ff8000000000000ULL) return 6;
  {
    F one = { .u = 0x3f800000 }, half_ulp = { .u = 0x33800000 };
    unsigned mode = 0x30, status;
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
    f.f = addf(one.f, half_ulp.f);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
    mode = 0;
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(mode) : "memory");
    if (f.u != 0x3f800001) return 7;
    if (!(status & 8)) return 8;
  }
  return 0;
}
