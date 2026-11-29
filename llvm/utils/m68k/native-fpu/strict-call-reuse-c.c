// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
extern float source32(float);
extern double source64(double);
extern void observe(void);
float c_reuse32(float x) {
  float a = source32(x);
  observe();
  return a + a;
}
double c_reuse64(double x) {
  double a = source64(x);
  observe();
  return a + a;
}
float c_original32(float x) {
  float a = source32(x);
  return a + x;
}
float c_multi32(float x) {
  float a = source32(x);
  observe();
  float b = a + a;
  observe();
  return a + b;
}
