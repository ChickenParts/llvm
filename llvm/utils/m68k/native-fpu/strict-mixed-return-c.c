// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
float mixed_c32(float raw, float op, int choose) {
  return choose ? __builtin_ceilf(op) : raw;
}
double mixed_c64(double raw, double op, int choose) {
  return choose ? __builtin_floor(op) : raw;
}
