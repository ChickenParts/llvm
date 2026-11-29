// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
float c_roundf(float x) { return __builtin_roundf(x); }
double c_round(double x) { return __builtin_round(x); }
float c_roundevenf(float x) { return __builtin_roundevenf(x); }
double c_roundeven(double x) { return __builtin_roundeven(x); }
long c_lrintf(float x) { return __builtin_lrintf(x); }
long c_lrint(double x) { return __builtin_lrint(x); }
long c_lroundf(float x) { return __builtin_lroundf(x); }
long c_lround(double x) { return __builtin_lround(x); }
long long c_llrint(double x) { return __builtin_llrint(x); }
long long c_llround(double x) { return __builtin_llround(x); }
float c_fmodf(float x, float y) { return __builtin_fmodf(x, y); }
double c_fmod(double x, double y) { return __builtin_fmod(x, y); }
float c_remainderf(float x, float y) { return __builtin_remainderf(x, y); }
double c_remainder(double x, double y) { return __builtin_remainder(x, y); }
double c_sin(double x) { return __builtin_sin(x); }
double c_log(double x) { return __builtin_log(x); }
double c_exp(double x) { return __builtin_exp(x); }
double c_pow(double x, double y) { return __builtin_pow(x, y); }
double c_sqrt(double x) { return __builtin_sqrt(x); }
double c_copysign(double x, double y) { return __builtin_copysign(x, y); }
double c_fabs(double x) { return __builtin_fabs(x); }
