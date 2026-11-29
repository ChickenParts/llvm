// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
#include <fenv.h>
extern float source(float);
extern void observe(float *);
#if CASE == 1
float test(float x, int n) { while (n-- > 0) x = x + 0.25f; return x; }
#elif CASE == 2
float test(float x, int n) { float a[3] = {x, 1.0f, 2.0f}; a[n & 1] += 0.5f; return a[n & 1]; }
#elif CASE == 3
float test(float x, int n) { float a = x + 1.0f; observe(&a); return a + (float)n; }
#elif CASE == 4
float test(float x, float y, int n) { return n ? x + 1.0f : y + 2.0f; }
#elif CASE == 5
float test(float x, int n) { volatile float a = x; while (n-- > 0) a = a + 0.5f; return a; }
#elif CASE == 6
int test(float x) { feclearexcept(FE_ALL_EXCEPT); volatile float a = x + 0.5f; return fetestexcept(FE_ALL_EXCEPT) + (a == 0); }
#elif CASE == 7
float test(float x, float y, int n) { float a = x + y; return n ? __builtin_roundf(a) : x; }
#elif CASE == 8
float test(float x, int n) { switch (n) { case 0: return x + 1.0f; case 1: return x - 1.0f; default: return x; } }
#elif CASE == 9
float test(float x) { float a = source(x); return a + x; }
#elif CASE == 10
float test(float x) { float a = x + 1.0f; if (a > 0.0f) a = source(a); return a; }
#elif CASE == 11
float test(float x, int n) { float a = 0; for (int i = 0; i < n; ++i) { a = a + x; if (a > 10) break; } return a; }
#elif CASE == 12
double test(double x, int n) { double a = x; while (n-- > 0) a = a - 0.25; return a; }
#endif
