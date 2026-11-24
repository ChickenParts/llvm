// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <malloc.h>

int dos32_check_malloc_header(void) {
  void *plain = malloc(32);
  if (!plain)
    return 1;

  void *zeroed = calloc(2, 16);
  if (!zeroed) {
    free(plain);
    return 2;
  }

  void *aligned = aligned_alloc(16, 64);
  if (!aligned) {
    free(zeroed);
    free(plain);
    return 3;
  }

  void *resized = realloc(plain, 64);
  if (!resized) {
    free(aligned);
    free(zeroed);
    free(plain);
    return 4;
  }

  free(resized);
  free(aligned);
  free(zeroed);
  return 0;
}
