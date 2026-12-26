// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <limits.h>
#include <stdio.h>
#ifdef __cplusplus
#include <cstdlib>
using std::rand;
using std::srand;
static_assert(RAND_MAX >= 32767, "C requires RAND_MAX >= 32767");
#else
#include <stdlib.h>
_Static_assert(RAND_MAX >= 32767, "C requires RAND_MAX >= 32767");
#endif

static int check_seed(unsigned seed) {
  int sequence[32];
  int varied = 0;
  srand(seed);
  for (unsigned i = 0; i < 32; ++i) {
    sequence[i] = rand();
    if (sequence[i] < 0 || sequence[i] > RAND_MAX)
      return 1;
    varied |= sequence[i] != sequence[0];
  }
  if (!varied)
    return 2;
  srand(seed);
  for (unsigned i = 0; i < 32; ++i)
    if (rand() != sequence[i])
      return 3;
  return 0;
}

int main(void) {
  int initial[8];
  for (unsigned i = 0; i < 8; ++i)
    initial[i] = rand();
  srand(1);
  for (unsigned i = 0; i < 8; ++i)
    if (rand() != initial[i])
      return 4;

  const unsigned seeds[] = {0, 1, 2, 0x80000000U, UINT_MAX};
  for (unsigned i = 0; i < sizeof(seeds) / sizeof(seeds[0]); ++i) {
    int result = check_seed(seeds[i]);
    if (result)
      return 5 + result;
  }
  srand(1);
  int first = rand();
  srand(2);
  if (rand() == first)
    return 9;

  puts("DOS32 RAND PASS");
  return 37;
}
