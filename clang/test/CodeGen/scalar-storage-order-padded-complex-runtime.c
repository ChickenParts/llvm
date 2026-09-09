// REQUIRES: native
// RUN: %clang -O0 %s -o %t && %t
// RUN: %clang -O2 %s -o %t && %t

// Constant and runtime complex components share full padded scalar storage.
#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REV __attribute__((scalar_storage_order("big-endian")))
#else
#define REV __attribute__((scalar_storage_order("little-endian")))
#endif
struct REV S {long double _Complex z[3];};
static struct S s={{1.0L,1.0Li,0.0L}};
__attribute__((noinline)) int check(struct S *p) {
return __real__ p->z[0]==1.0L && __imag__ p->z[0]==0.0L && __real__ p->z[1]==0.0L && __imag__ p->z[1]==1.0L && p->z[2]==0.0L;
}
__attribute__((noinline)) void update(struct S *p) {
  p->z[0] = 2.0L + 3.0Li;
  __real__ p->z[0] = 1.0L;
  __imag__ p->z[0] = 0.0L;
}
int main(void) {
  if (!check(&s)) return 1;
  update(&s);
  if (!check(&s)) return 2;
  return s.z[0] != 1.0L || s.z[1] != 1.0Li;
}
