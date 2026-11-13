typedef union { float f; unsigned u; } F;
extern float __divsf3(float, float), __mulsf3(float, float);
static volatile F fzero = { .u = 0 }, fnegzero = { .u = 0x80000000U };
static volatile F fone = { .u = 0x3f800000U }, ftwo = { .u = 0x40000000U };
static volatile F finf = { .u = 0x7f800000U }, fsnan = { .u = 0x7f800001U };
static volatile F fmin = { .u = 0x00800000U }, ftiny = { .u = 1 }, fhalf = { .u = 0x3f000000U };
typedef union { double f; unsigned long long u; } D;
extern double __divdf3(double, double);
extern double __muldf3(double, double);
__attribute__((noinline)) static double c_mul(double a, double b) { return a * b; }
__attribute__((noinline)) static double c_div(double a, double b) { return a / b; }
__attribute__((noinline)) static float c_mulf(float a, float b) { return a * b; }
__attribute__((noinline)) static float c_divf(float a, float b) { return a / b; }
static volatile D zero = { .u = 0 }, negzero = { .u = 0x8000000000000000ULL };
static volatile D one = { .u = 0x3ff0000000000000ULL }, two = { .u = 0x4000000000000000ULL };
static volatile D inf = { .u = 0x7ff0000000000000ULL }, nan = { .u = 0x7ff8000000000001ULL };
static volatile D max = { .u = 0x7fefffffffffffffULL }, min = { .u = 0x0010000000000000ULL };
static volatile D tiny = { .u = 1 }, half = { .u = 0x3fe0000000000000ULL };
static volatile D three = { .u = 0x4008000000000000ULL }, snan = { .u = 0x7ff0000000000001ULL };
static volatile D halfway_a = { .u = 0x1ff29bfd8fd21a01ULL };
static volatile D halfway_b = { .u = 0x2005128dab31988eULL };
#define RESET __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory")
#define READ __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory")
int main(void) {
  unsigned status = 0; D r;
  RESET; r.f = __divdf3(zero.f, zero.f); READ;
  if ((r.u & 0x7ff8000000000000ULL) != 0x7ff8000000000000ULL || !(status & 128)) return 1;
  status = 0; RESET; r.f = __divdf3(one.f, zero.f); READ;
  if (r.u != 0x7ff0000000000000ULL || !(status & 16)) return 2;
  status = 0; RESET; r.f = __muldf3(inf.f, zero.f); READ;
  if ((r.u & 0x7ff8000000000000ULL) != 0x7ff8000000000000ULL || !(status & 128)) return 3;
  status = 0; RESET; r.f = __divdf3(negzero.f, two.f); READ;
  if (r.u != 0x8000000000000000ULL || (status & 0xf8)) return 4;
  status = 0; RESET; r.f = __muldf3(nan.f, one.f); READ;
  if ((r.u & 0x7ff8000000000000ULL) != 0x7ff8000000000000ULL || (status & 128)) return 5;
  status = 0; RESET; r.f = __muldf3(one.f, two.f); READ;
  if (r.u != 0x4000000000000000ULL || (status & 0xf8)) return 6;
  status = 0; RESET; r.f = __muldf3(max.f, two.f); READ;
  if (r.u != 0x7ff0000000000000ULL || (status & 72) != 72) return 7;
  status = 0; RESET; r.f = __muldf3(min.f, half.f); READ;
  if (r.u != 0x0008000000000000ULL || (status & 40)) return 8;
  status = 0; RESET; r.f = __muldf3(tiny.f, half.f); READ;
  if (r.u != 0 || (status & 40) != 40) return 9;
  status = 0; RESET; r.f = __divdf3(one.f, three.f); READ;
  if (r.u != 0x3fd5555555555555ULL || (status & 0xf8) != 8) return 10;
  status = 128; RESET; r.f = __muldf3(one.f, two.f); READ;
  if (r.u != 0x4000000000000000ULL || !(status & 128)) return 11;
  status = 0; RESET; r.f = __muldf3(snan.f, one.f); READ;
  if ((r.u & 0x7ff8000000000000ULL) != 0x7ff8000000000000ULL || !(status & 128)) return 12;
  F f;
  status = 0; RESET; f.f = __divsf3(fzero.f, fzero.f); READ;
  if ((f.u & 0x7fc00000U) != 0x7fc00000U || !(status & 128)) return 13;
  status = 0; RESET; f.f = __divsf3(fone.f, fzero.f); READ;
  if (f.u != 0x7f800000U || !(status & 16)) return 14;
  status = 0; RESET; f.f = __mulsf3(finf.f, fzero.f); READ;
  if ((f.u & 0x7fc00000U) != 0x7fc00000U || !(status & 128)) return 15;
  status = 0; RESET; f.f = __divsf3(fnegzero.f, ftwo.f); READ;
  if (f.u != 0x80000000U || (status & 0xf8)) return 16;
  status = 0; RESET; f.f = __mulsf3(fmin.f, fhalf.f); READ;
  if (f.u != 0x00400000U || (status & 40)) return 17;
  status = 0; RESET; f.f = __mulsf3(ftiny.f, fhalf.f); READ;
  if (f.u != 0 || (status & 40) != 40) return 18;
  status = 0; RESET; f.f = __mulsf3(fsnan.f, fone.f); READ;
  if ((f.u & 0x7fc00000U) != 0x7fc00000U || !(status & 128)) return 19;
  r.f = c_mul(one.f, two.f); if (r.u != 0x4000000000000000ULL) return 20;
  r.f = c_div(one.f, two.f); if (r.u != 0x3fe0000000000000ULL) return 21;
  f.f = c_mulf(fone.f, ftwo.f); if (f.u != 0x40000000U) return 22;
  f.f = c_divf(fone.f, ftwo.f); if (f.u != 0x3f000000U) return 23;
  status = 0; RESET; r.f = c_mul(halfway_a.f, halfway_b.f); READ;
  if (r.u != 0x000c412887e67381ULL || !(status & 8)) return 24;
  return 0;


}
