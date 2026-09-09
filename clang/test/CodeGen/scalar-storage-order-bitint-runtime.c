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
      __builtin_memcmp(bytes + __builtin_offsetof(struct Values, s), s, sizeof(s)))
    return 1;
  if (!equal(&v)) return 2;
  v.s = -1;
  __builtin_memcpy(bytes, &v, sizeof(v));
  for (unsigned i = 0; i != sizeof(s); ++i)
    if (bytes[__builtin_offsetof(struct Values, s) + i] != 255) return 3;
  return v.s != -1;
}
