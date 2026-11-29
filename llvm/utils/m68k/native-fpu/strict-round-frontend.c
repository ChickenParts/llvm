// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
float test_ceilf(float x) { return __builtin_ceilf(x); }
float test_floorf(float x) { return __builtin_floorf(x); }
float test_truncf(float x) { return __builtin_truncf(x); }
float test_rintf(float x) { return __builtin_rintf(x); }
float test_nearbyintf(float x) { return __builtin_nearbyintf(x); }
double test_ceil(double x) { return __builtin_ceil(x); }
double test_floor(double x) { return __builtin_floor(x); }
double test_trunc(double x) { return __builtin_trunc(x); }
double test_rint(double x) { return __builtin_rint(x); }
double test_nearbyint(double x) { return __builtin_nearbyint(x); }
