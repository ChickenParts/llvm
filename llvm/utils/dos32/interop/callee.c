// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

extern volatile int dos32_input;
volatile int dos32_data[] = {1, 11, 13};
volatile int *dos32_mid = &dos32_data[1];
int dos32_delta = 4;

int dos32_transform(int x) {
  return 3 * x + dos32_input + *dos32_mid;
}
