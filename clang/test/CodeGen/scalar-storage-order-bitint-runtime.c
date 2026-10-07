// REQUIRES: native
// RUN: %clang -O0 %s -o %t && %t
// RUN: %clang -O2 %s -o %t && %t

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE __attribute__((scalar_storage_order("big-endian")))
#else
#define REVERSE __attribute__((scalar_storage_order("little-endian")))
#endif

struct REVERSE Values { unsigned _BitInt(24) u; _BitInt(40) s; };
__attribute__((noinline)) void set(struct Values *v) {
  v->u = 0x123456;
  v->s = 0x0102030405LL;
}
__attribute__((noinline)) int equal(struct Values *v) {
  return v->u == 0x123456 && v->s == 0x0102030405LL;
}

#ifdef __SIZEOF_INT128__
#define DECLARE_UNSIGNED_BITINT_WIDTH(N)                                      \
  struct REVERSE Values##N { unsigned _BitInt(N) f; };                       \
  __attribute__((noinline)) static void set##N(                               \
      struct Values##N *v, unsigned __int128 value) {                         \
    v->f = (unsigned _BitInt(N))value;                                         \
  }                                                                            \
  __attribute__((noinline)) static unsigned _BitInt(N) get##N(                 \
      struct Values##N *v) {                                                   \
    return v->f;                                                               \
  }

DECLARE_UNSIGNED_BITINT_WIDTH(9)
DECLARE_UNSIGNED_BITINT_WIDTH(12)
DECLARE_UNSIGNED_BITINT_WIDTH(17)
DECLARE_UNSIGNED_BITINT_WIDTH(24)
DECLARE_UNSIGNED_BITINT_WIDTH(33)
DECLARE_UNSIGNED_BITINT_WIDTH(40)
DECLARE_UNSIGNED_BITINT_WIDTH(48)
DECLARE_UNSIGNED_BITINT_WIDTH(56)
DECLARE_UNSIGNED_BITINT_WIDTH(65)
DECLARE_UNSIGNED_BITINT_WIDTH(100)

static unsigned char expected_reverse_byte(unsigned __int128 value,
                                           unsigned storageBytes,
                                           unsigned logicalBytes,
                                           unsigned byteIndex) {
#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  const unsigned paddingBytes = storageBytes - logicalBytes;
  if (byteIndex < paddingBytes)
    return 0;
  byteIndex -= paddingBytes;
  return (unsigned char)(value >> (8 * (logicalBytes - byteIndex - 1)));
#else
  if (byteIndex >= logicalBytes)
    return 0;
  return (unsigned char)(value >> (8 * byteIndex));
#endif
}

#define CHECK_UNSIGNED_BITINT_WIDTH(N, V)                                     \
  do {                                                                         \
    struct Values##N object;                                                   \
    volatile unsigned __int128 source = (V);                                   \
    const unsigned __int128 expectedValue =                                    \
        (unsigned __int128)source & (((unsigned __int128)1 << N) - 1);         \
    const unsigned logicalBytes = (N + 7) / 8;                                 \
    const unsigned storageBytes = sizeof(object);                              \
    unsigned char *actualBytes = (unsigned char *)&object;                     \
    if (storageBytes < logicalBytes || storageBytes > sizeof(expectedValue))   \
      return 1;                                                                \
    __builtin_memset(&object, 0xEE, sizeof(object));                           \
    set##N(&object, source);                                                   \
    if ((unsigned __int128)get##N(&object) != expectedValue)                  \
      return 1;                                                                \
    for (unsigned i = 0; i < storageBytes; ++i)                                \
      if (actualBytes[i] != expected_reverse_byte(                            \
                               expectedValue, storageBytes, logicalBytes, i))  \
        return 1;                                                              \
  } while (0)

static int check_unsigned_bitint_widths(void) {
  CHECK_UNSIGNED_BITINT_WIDTH(9, 0x1A5);
  CHECK_UNSIGNED_BITINT_WIDTH(12, 0xF32A);
  CHECK_UNSIGNED_BITINT_WIDTH(17, 0x1F932D);
  CHECK_UNSIGNED_BITINT_WIDTH(24, 0x0F932D);
  CHECK_UNSIGNED_BITINT_WIDTH(33, ((unsigned __int128)1 << 32) | 0x0F932D5B);
  CHECK_UNSIGNED_BITINT_WIDTH(40,
                              ((unsigned __int128)0x0F << 32) | 0x932D5B7A);
  CHECK_UNSIGNED_BITINT_WIDTH(48,
                              ((unsigned __int128)0x0F93 << 32) | 0x2D5B7A11);
  CHECK_UNSIGNED_BITINT_WIDTH(
      56, ((unsigned __int128)0x0F932D << 32) | 0x5B7A1122);
  CHECK_UNSIGNED_BITINT_WIDTH(
      65, ((unsigned __int128)1 << 64) | 0x0F932D5B7A112233);
  CHECK_UNSIGNED_BITINT_WIDTH(
      100, ((unsigned __int128)0xA1B2C3 << 76) |
               ((unsigned __int128)0x4D5E6F7A << 32) | 0x0F932D5B);
  return 0;
}
#endif

int main(void) {
  struct Values v = {0};
  set(&v);
  unsigned char bytes[sizeof(v)];
  __builtin_memcpy(bytes, &v, sizeof(v));
#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  const unsigned char u[] = {0, 0x12, 0x34, 0x56};
  const unsigned char s[] = {0, 0, 0, 1, 2, 3, 4, 5};
#else
  const unsigned char u[] = {0x56, 0x34, 0x12, 0};
  const unsigned char s[] = {5, 4, 3, 2, 1, 0, 0, 0};
#endif
  if (__builtin_memcmp(bytes, u, sizeof(u)) ||
      __builtin_memcmp(bytes + __builtin_offsetof(struct Values, s), s,
                       sizeof(s)))
    return 1;
  if (!equal(&v)) return 2;
  v.s = -1;
  __builtin_memcpy(bytes, &v, sizeof(v));
  for (unsigned i = 0; i != sizeof(s); ++i)
    if (bytes[__builtin_offsetof(struct Values, s) + i] != 255) return 3;
  if (v.s != -1) return 3;
#ifdef __SIZEOF_INT128__
  if (check_unsigned_bitint_widths()) return 4;
#endif

  struct REVERSE SignedPadding { _BitInt(24) value; } signedPadding;
  signedPadding.value = -2;
  unsigned char signedBytes[sizeof(signedPadding)];
  __builtin_memcpy(signedBytes, &signedPadding, sizeof(signedPadding));
#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  const unsigned char signedExpected[] = {0xFF, 0xFF, 0xFF, 0xFE};
#else
  const unsigned char signedExpected[] = {0xFE, 0xFF, 0xFF, 0xFF};
#endif
  if (sizeof(signedPadding) != sizeof(signedExpected) ||
      __builtin_memcmp(signedBytes, signedExpected, sizeof(signedExpected)))
    return 5;
  return signedPadding.value != -2;
}
