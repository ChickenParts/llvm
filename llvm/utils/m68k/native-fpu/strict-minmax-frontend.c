#pragma STDC FENV_ACCESS ON
float minf(float a, float b) { return __builtin_fminf(a, b); }
float maxf(float a, float b) { return __builtin_fmaxf(a, b); }
double mind(double a, double b) { return __builtin_fmin(a, b); }
double maxd(double a, double b) { return __builtin_fmax(a, b); }
