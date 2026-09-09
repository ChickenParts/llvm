// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

static volatile float left_operand = 19.0f;
static volatile float right_operand = 4.0f;
static volatile float results[5];

int main(void) {
  float left = left_operand;
  float right = right_operand;
  int ordered;

  results[0] = left + right;
  results[1] = left - right;
  results[2] = left * right;
  results[3] = left / right;
  results[4] = -left;

  ordered = left > right && left != right && right < left;
  return ordered && results[0] > results[1] && results[2] > results[0] &&
                 results[3] > right && results[4] < 0.0f
             ? 0
             : 1;
}
