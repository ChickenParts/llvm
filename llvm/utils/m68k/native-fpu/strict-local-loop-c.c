// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
float c_loop32(float x, int n) {
  while (n-- > 0)
    x = x + 0.25f;
  return x;
}
double c_loop64(double x, int n) {
  while (n-- > 0)
    x = x - 0.25;
  return x;
}
#include <fenv.h>
int c_loop_env(float x, int n) {
  feclearexcept(FE_ALL_EXCEPT);
  volatile float y = x;
  while (n-- > 0)
    y = y + 0.25f;
  return !!fetestexcept(FE_INEXACT);
}
