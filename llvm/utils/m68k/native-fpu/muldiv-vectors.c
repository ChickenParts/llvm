#include "muldiv-vectors.h"
typedef union { float f; unsigned u; } F;
typedef union { double f; unsigned long long u; } D;
__attribute__((noinline)) static float mulf(float a, float b) { return a * b; }
__attribute__((noinline)) static float divf(float a, float b) { return a / b; }
__attribute__((noinline)) static double muld(double a, double b) { return a * b; }
__attribute__((noinline)) static double divd(double a, double b) { return a / b; }

int main(void) {
  for (unsigned i = 0; i < sizeof(f32_vectors) / sizeof(f32_vectors[0]); ++i)
    for (unsigned op = 0; op < 2; ++op)
      for (unsigned m = 0; m < 4; ++m) {
        unsigned mode = m << 4, status = 8, after;
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(mode), "d"(status) : "memory");
        F a = { .u = f32_vectors[i].a }, b = { .u = f32_vectors[i].b }, r;
        r.f = op ? divf(a.f, b.f) : mulf(a.f, b.f);
        __asm__ volatile("fmove.l %%fpcr, %0\n\tfmove.l %%fpsr, %1" : "=d"(after), "=d"(status) :: "memory");
        if (after != mode || !(status & 8) || r.u != f32_vectors[i].expected[op][m]) return 1;
      }
  for (unsigned i = 0; i < sizeof(f64_vectors) / sizeof(f64_vectors[0]); ++i)
    for (unsigned op = 0; op < 2; ++op)
      for (unsigned m = 0; m < 4; ++m) {
        unsigned mode = m << 4, status = 8, after;
        __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(mode), "d"(status) : "memory");
        D a = { .u = f64_vectors[i].a }, b = { .u = f64_vectors[i].b }, r;
        r.f = op ? divd(a.f, b.f) : muld(a.f, b.f);
        __asm__ volatile("fmove.l %%fpcr, %0\n\tfmove.l %%fpsr, %1" : "=d"(after), "=d"(status) :: "memory");
        if (after != mode || !(status & 8) || r.u != f64_vectors[i].expected[op][m]) return 2;
      }
  return 0;
}
