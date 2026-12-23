_Static_assert(sizeof(long long) == 8, "VAX long long width");
_Static_assert(sizeof(unsigned long long) == 8, "VAX unsigned long long width");

extern long long __moddi3(long long, long long);
extern unsigned long long __umoddi3(unsigned long long, unsigned long long);
extern _Complex float __mulsc3(float, float, float, float);
extern _Complex double __muldc3(double, double, double, double);
extern _Complex float __divsc3(float, float, float, float);
extern _Complex double __divdc3(double, double, double, double);

static volatile float ComplexFloat[] = {3.0f, 4.0f, 1.0f, -2.0f, 0x1p80f,
                                        0x1p-80f};
static volatile double ComplexDouble[] = {3.0, 4.0, 1.0, -2.0, 0x1p600,
                                         0x1p-600};

static volatile long long SignedNumerators[] = {
    123456789012345LL,
    -123456789012345LL,
    0x123456789abcdefLL,
    -9223372036854775807LL,
};
static volatile long long SignedDenominators[] = {
    12345LL,
    12345LL,
    -0x12345LL,
    97LL,
};
static volatile long long SignedQuotients[] = {
    10000549940LL,
    -10000549940LL,
    -1099517591584LL,
    -95086309658296657LL,
};
static volatile long long SignedRemainders[] = {3045LL, -3045LL, 25935LL, -78LL};

static volatile unsigned long long UnsignedNumerators[] = {
    0xfedcba9876543210ULL,
    0x8000000000000001ULL,
    0x7fffffffffffffffULL,
};
static volatile unsigned long long UnsignedDenominators[] = {
    0x1234567ULL,
    0x100000001ULL,
    0x123456789ULL,
};
static volatile unsigned long long UnsignedQuotients[] = {
    0xe0000069e0ULL,
    0x7fffffffULL,
    0x70800000ULL,
};
static volatile unsigned long long UnsignedRemainders[] = {
    0x38f0ULL,
    0x80000002ULL,
    0x4b7fffffULL,
};

static volatile unsigned long long MultiplyLeft[] = {
    0xffffffffffffffffULL,
    0x123456789abcdef0ULL,
    0x100000001ULL,
};
static volatile unsigned long long MultiplyRight[] = {
    2ULL,
    0xfedcba9876543210ULL,
    0x100000003ULL,
};
static volatile unsigned long long MultiplyProducts[] = {
    0xfffffffffffffffeULL,
    0x236d88fe5618cf00ULL,
    0x400000003ULL,
};

int vax_builtins_smoke(void) {
  for (unsigned i = 0;
       i != sizeof(SignedNumerators) / sizeof(SignedNumerators[0]); ++i) {
    long long numerator = SignedNumerators[i];
    long long denominator = SignedDenominators[i];
    if (numerator / denominator != SignedQuotients[i])
      return 10 + (int)i;
    if (__moddi3(numerator, denominator) != SignedRemainders[i])
      return 20 + (int)i;
  }

  for (unsigned i = 0;
       i != sizeof(UnsignedNumerators) / sizeof(UnsignedNumerators[0]); ++i) {
    unsigned long long numerator = UnsignedNumerators[i];
    unsigned long long denominator = UnsignedDenominators[i];
    if (numerator / denominator != UnsignedQuotients[i])
      return 30 + (int)i;
    if (__umoddi3(numerator, denominator) != UnsignedRemainders[i])
      return 40 + (int)i;
  }

  for (unsigned i = 0; i != sizeof(MultiplyLeft) / sizeof(MultiplyLeft[0]); ++i) {
    if (MultiplyLeft[i] * MultiplyRight[i] != MultiplyProducts[i])
      return 50 + (int)i;
  }

  float a = ComplexFloat[0], b = ComplexFloat[1];
  float c = ComplexFloat[2], d = ComplexFloat[3];
  double A = ComplexDouble[0], B = ComplexDouble[1];
  double C = ComplexDouble[2], D = ComplexDouble[3];
  _Complex float mf = __mulsc3(a, b, c, d);
  _Complex double md = __muldc3(A, B, C, D);
  if (__real__ mf != 11.0f || __imag__ mf != -2.0f)
    return 60;
  if (__real__ md != 11.0 || __imag__ md != -2.0)
    return 61;
  _Complex float df = __divsc3(a, b, c, d);
  _Complex double dd = __divdc3(A, B, C, D);
  if (__real__ df != -1.0f || __imag__ df != 2.0f)
    return 62;
  if (__real__ dd != -1.0 || __imag__ dd != 2.0)
    return 63;

  // These division cases would overflow or underflow if the squared
  // denominator were computed without scaling.
  for (unsigned i = 4; i != 6; ++i) {
    float f = ComplexFloat[i];
    double g = ComplexDouble[i];
    df = __divsc3(f, f, f, f);
    dd = __divdc3(g, g, g, g);
    if (__real__ df != 1.0f || __imag__ df != 0.0f)
      return 64 + (int)i;
    if (__real__ dd != 1.0 || __imag__ dd != 0.0)
      return 66 + (int)i;
  }

  return 0;
}
