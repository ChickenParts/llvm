// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Exercise original SDK startup, pointer returns, and variadic libc calls.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
  char *buffer;
  if (argc < 1 || !argv || !argv[0])
    return 1;
  buffer = malloc(64);
  if (!buffer)
    return 2;
  if (strcpy(buffer, "LLVM-NEXTSTEP-SDK-PASS") != buffer)
    return 3;
  if (strcmp(buffer, "LLVM-NEXTSTEP-SDK-PASS"))
    return 4;
  // NeXT's original printf returns zero on success, or EOF on failure.
  if (printf("%s argc=%d\n", buffer, argc) < 0)
    return 5;
  free(buffer);
  return 0;
}
