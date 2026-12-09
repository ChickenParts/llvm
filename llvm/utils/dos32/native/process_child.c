// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>

static int descriptor_has_flags(int fd, int expected) {
  errno = 0;
  int flags = fcntl(fd, F_GETFD);
  if (expected < 0)
    return flags == -1 && errno == EBADF;
  return flags == expected;
}

int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "REDIRECT") == 0) {
    static const char output[] = "CHILD-REDIRECT-OK";
    return write(STDOUT_FILENO, output, sizeof(output) - 1) ==
                   (ssize_t)(sizeof(output) - 1)
               ? 29
               : 58;
  }
  if (argc == 7 && !strcmp(argv[1], "CLOEXEC")) {
    int open_close_on_exec = (int)strtol(argv[2], NULL, 10);
    int mutable_close_on_exec = (int)strtol(argv[3], NULL, 10);
    int inherited = (int)strtol(argv[4], NULL, 10);
    int duplicated = (int)strtol(argv[5], NULL, 10);
    int dup2_target = (int)strtol(argv[6], NULL, 10);
    if (!descriptor_has_flags(open_close_on_exec, -1))
      return 51;
    if (!descriptor_has_flags(mutable_close_on_exec, -1))
      return 57;
    if (!descriptor_has_flags(inherited, 0))
      return 52;
    if (!descriptor_has_flags(duplicated, 0))
      return 53;
    if (!descriptor_has_flags(dup2_target, 0))
      return 54;
    FILE *marker = fopen("CLOEXEC.OK", "w");
    if (!marker || fputs("ok", marker) == EOF || fclose(marker))
      return 6;
    return 23;
  }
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
