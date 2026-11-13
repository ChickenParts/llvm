typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
static volatile F fone = { .u = 0x3f800000 }, ftwo = { .u = 0x40000000 };
static volatile F fnan = { .u = 0x7fc00001 }, fzero = { .u = 0x80000000 };
static volatile D done = { .u = 0x3ff0000000000000ULL }, dtwo = { .u = 0x4000000000000000ULL };
static volatile D dnan = { .u = 0x7ff8000000000001ULL }, dzero = { .u = 0x8000000000000000ULL };
#define FN(name, type, op) __attribute__((noinline)) int name(type a, type b) { return a op b; }
FN(flt, float, <) FN(fle, float, <=) FN(fgt, float, >)
FN(fge, float, >=) FN(feq, float, ==) FN(fne, float, !=)
FN(dlt, double, <) FN(dle, double, <=) FN(dgt, double, >)
FN(dge, double, >=) FN(deq, double, ==) FN(dne, double, !=)
__attribute__((noinline)) int fun(float a, float b) { return __builtin_isunordered(a, b); }
__attribute__((noinline)) int dun(double a, double b) { return __builtin_isunordered(a, b); }
__attribute__((noinline)) float fsign(float a, float b) { return __builtin_copysignf(a, b); }
__attribute__((noinline)) double dsign(double a, double b) { return __builtin_copysign(a, b); }
static volatile int branch_result;
__attribute__((noinline)) static void branch_yes(void) { branch_result = 1; }
__attribute__((noinline)) static void branch_no(void) { branch_result = 2; }
__attribute__((noinline)) static void branch_lt(double a, double b) {
  if (a < b) branch_yes(); else branch_no();
}
int main(void) {
  if (flt(fone.f, ftwo.f) != 1 || fle(fone.f, ftwo.f) != 1 ||
      fgt(fone.f, ftwo.f) || fge(fone.f, ftwo.f) || feq(fone.f, ftwo.f) ||
      fne(fone.f, ftwo.f) != 1) return 1;
  if (dlt(done.f, dtwo.f) != 1 || dle(done.f, dtwo.f) != 1 ||
      dgt(done.f, dtwo.f) || dge(done.f, dtwo.f) || deq(done.f, dtwo.f) ||
      dne(done.f, dtwo.f) != 1) return 2;
  if (fgt(ftwo.f, fone.f) != 1 || fge(ftwo.f, fone.f) != 1 ||
      dgt(dtwo.f, done.f) != 1 || dge(dtwo.f, done.f) != 1) return 3;
  if (feq(fzero.f, 0.0f) != 1 || deq(dzero.f, 0.0) != 1 ||
      fle(fone.f, fone.f) != 1 || dge(done.f, done.f) != 1) return 4;
  if (flt(fnan.f, fone.f) || fle(fnan.f, fone.f) || fgt(fnan.f, fone.f) ||
      fge(fnan.f, fone.f) || feq(fnan.f, fone.f) || fne(fnan.f, fone.f) != 1 ||
      fun(fnan.f, fone.f) != 1 || fun(fone.f, ftwo.f)) return 5;
  if (dlt(dnan.f, done.f) || dle(dnan.f, done.f) || dgt(dnan.f, done.f) ||
      dge(dnan.f, done.f) || deq(dnan.f, done.f) || dne(dnan.f, done.f) != 1 ||
      dun(dnan.f, done.f) != 1 || dun(done.f, dtwo.f)) return 6;
  branch_lt(done.f, dtwo.f); if (branch_result != 1) return 7;
  branch_lt(dtwo.f, done.f); if (branch_result != 2) return 8;
  branch_lt(dnan.f, done.f); if (branch_result != 2) return 9;
  F f; D d;
  f.f = fsign(fone.f, fzero.f); if (f.u != 0xbf800000U) return 10;
  d.f = dsign(done.f, dzero.f); if (d.u != 0xbff0000000000000ULL) return 11;
  f.f = fsign(fzero.f, fone.f); if (f.u != 0) return 12;
  d.f = dsign(dzero.f, done.f); if (d.u != 0) return 13;
  return 0;
}
