// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
float c_phi32(float x) {
  float a = x < 0.0f ? x : -x;
  return a + 1.0f;
}
double c_phi64(double x) {
  double a = x < 0.0 ? x : -x;
  return a + 1.0;
}
