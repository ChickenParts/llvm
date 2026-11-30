_Static_assert(sizeof(long long) == 8, "VAX long long width");
_Static_assert(sizeof(unsigned long long) == 8, "VAX unsigned long long width");

extern long long __moddi3(long long, long long);
extern unsigned long long __umoddi3(unsigned long long, unsigned long long);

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

  return 0;
}
