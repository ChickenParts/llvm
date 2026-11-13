typedef union { double f; unsigned long long u; } D;
typedef union { float f; unsigned u; } F;
static volatile D a = { .u = 0x3ff8000000000000ULL }, b = { .u = 0x4002000000000000ULL };
static volatile F x = { .u = 0x3fc00000U }, y = { .u = 0x40100000U };
__attribute__((noinline)) double mul(double a, double b) { return a * b; }
__attribute__((noinline)) double divi(double a, double b) { return a / b; }
__attribute__((noinline)) float mulf(float a, float b) { return a * b; }
__attribute__((noinline)) float divf(float a, float b) { return a / b; }
int main(void) {
  D d; F f;
  d.f = mul(a.f, b.f); if (d.u != 0x400b000000000000ULL) return 1;
  d.f = divi(a.f, b.f); if (d.u != 0x3fe5555555555555ULL) return 2;
  f.f = mulf(x.f, y.f); if (f.u != 0x40580000U) return 3;
  f.f = divf(x.f, y.f); if (f.u != 0x3f2aaaabU) return 4;
  return 0;
}
