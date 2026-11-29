// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
float mixed_case(float x, float y, int n) {
  float a = x + y;
  return n ? __builtin_roundf(a) : x;
}
