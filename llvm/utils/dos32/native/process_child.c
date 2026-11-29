// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int main(int argc, char **argv) {
  if (argc != 4 || strcmp(argv[2], "one two") || argv[3][0])
    return 1;
  if (strcmp(argv[1], "SHELL") && strtol(argv[1], NULL, 10) != (long)getppid())
    return 2;
  const char *value = getenv("PROC_TEST");
  if (!value || strcmp(value, "original"))
    return 3;
  if (!strcmp(argv[1], "SHELL")) {
    FILE *marker = fopen("SHELL.OK", "w");
    if (!marker || fputs("ok", marker) == EOF || fclose(marker))
      return 4;
  }
  return 23;
}
