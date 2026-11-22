// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

volatile int dos32_input = 7;
extern int dos32_delta;
extern int dos32_transform(int);

int dos32_call(void) {
  return dos32_transform(dos32_input) + dos32_delta;
}
