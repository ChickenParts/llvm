// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
float ties_roundf(float x) { return __builtin_roundf(x); }
double ties_round(double x) { return __builtin_round(x); }
float ties_evenf(float x) { return __builtin_roundevenf(x); }
double ties_even(double x) { return __builtin_roundeven(x); }
