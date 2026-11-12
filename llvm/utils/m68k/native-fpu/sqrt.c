typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
static volatile F fs = { .u = 0x40000000 }, fn = { .u = 0xbf800000 };
static volatile D ds = { .u = 0x4000000000000000ULL }, dn = { .u = 0xbff0000000000000ULL };
__attribute__((noinline)) float fsqrtfn(float x) { return __builtin_sqrtf(x); }
__attribute__((noinline)) double dsqrtfn(double x) { return __builtin_sqrt(x); }
int main(void) {
 F f; D d;
 f.f = fsqrtfn(fs.f); if (f.u != 0x3fb504f3) return 1;
 d.f = dsqrtfn(ds.f); if (d.u != 0x3ff6a09e667f3bcdULL) return 2;
 f.f = fsqrtfn(fn.f); volatile unsigned fu = f.u;
 if ((fu & 0x7f800000) != 0x7f800000 || !(fu & 0x007fffff)) return 3;
 d.f = dsqrtfn(dn.f); volatile unsigned long long du = d.u;
 if ((du & 0x7ff0000000000000ULL) != 0x7ff0000000000000ULL || !(du & 0x000fffffffffffffULL)) return 4;
 return 0;
}
