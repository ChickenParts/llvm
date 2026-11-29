// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
extern void capture32(float *);
extern void capture64(double *);
extern void mutate32(void), mutate64(void), record(int), observe32(float *);
float c_alias32(float x) {
  float a = x + 1.0f;
  capture32(&a);
  int first = (int)a;
  record(first);
  mutate32();
  return a + 2.0f;
}
double c_alias64(double x) {
  double a = x + 1.0;
  capture64(&a);
  mutate64();
  return a + 2.0;
}
float c_alias_original(float x, int n) {
  float a = x + 1.0f;
  observe32(&a);
  return a + (float)n;
}
