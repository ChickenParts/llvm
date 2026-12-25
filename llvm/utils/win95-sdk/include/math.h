// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_MATH_H
#define __WIN95_SDK_MATH_H

#define FP_NAN 0
#define FP_INFINITE 1
#define FP_ZERO 2
#define FP_SUBNORMAL 3
#define FP_NORMAL 4
#define MATH_ERRNO 1
#define MATH_ERREXCEPT 2
#define math_errhandling (MATH_ERRNO | MATH_ERREXCEPT)
#define HUGE_VAL __builtin_huge_val()
#define HUGE_VALF __builtin_huge_valf()
#define HUGE_VALL __builtin_huge_vall()
#define INFINITY __builtin_inff()
#define NAN __builtin_nanf("")
#define FP_ILOGB0 (-__INT_MAX__ - 1)
#define FP_ILOGBNAN __INT_MAX__

#ifndef __cplusplus
#define isfinite(x) __builtin_isfinite(x)
#define isinf(x) __builtin_isinf(x)
#define isnan(x) __builtin_isnan(x)
#define isnormal(x) __builtin_isnormal(x)
#define signbit(x) __builtin_signbit(x)
#define fpclassify(x) __builtin_fpclassify(FP_NAN, FP_INFINITE, FP_NORMAL, FP_SUBNORMAL, FP_ZERO, x)
#endif

#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) double __cdecl acos(double value);
__declspec(dllimport) double __cdecl asin(double value);
__declspec(dllimport) double __cdecl atan(double value);
double __cdecl rint(double value);
double __cdecl round(double value);
double __cdecl exp2(double value);
long __cdecl lround(double value);
double __cdecl log1p(double value);
double __cdecl logb(double value);
double __cdecl log2(double value);
float __cdecl log2f(float value);
float __cdecl ceilf(float value);
__declspec(dllimport) double __cdecl ceil(double value);
__declspec(dllimport) double __cdecl cos(double value);
__declspec(dllimport) double __cdecl cosh(double value);
__declspec(dllimport) double __cdecl exp(double value);
__declspec(dllimport) double __cdecl fabs(double value);
__declspec(dllimport) double __cdecl floor(double value);
__declspec(dllimport) double __cdecl log(double value);
__declspec(dllimport) double __cdecl log10(double value);
__declspec(dllimport) double __cdecl sin(double value);
__declspec(dllimport) double __cdecl sinh(double value);
__declspec(dllimport) double __cdecl sqrt(double value);
__declspec(dllimport) double __cdecl tan(double value);
__declspec(dllimport) double __cdecl tanh(double value);
__declspec(dllimport) double __cdecl atan2(double left, double right);
__declspec(dllimport) double __cdecl fmod(double left, double right);
__declspec(dllimport) double __cdecl pow(double left, double right);
__declspec(dllimport) double __cdecl frexp(double value, int *exponent);
__declspec(dllimport) double __cdecl ldexp(double value, int exponent);
__declspec(dllimport) double __cdecl modf(double value, double *integer);
float atan2f(float left, float right);
long double atan2l(long double left, long double right);
#ifdef __cplusplus
}
#endif
#endif
