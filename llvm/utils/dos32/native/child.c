// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>

static int equal(const char *left, const char *right) {
  while (*left && *left == *right) {
    ++left;
    ++right;
  }
  return *left == *right;
}

static int is_closed(int fd) {
  return fcntl(fd, F_GETFD) == -1 && errno == EBADF;
}

int main(int argc, char **argv, char **envp) {
  if (argc == 5 && equal(argv[1], "pipe handles"))
    return is_closed(atoi(argv[2])) && is_closed(atoi(argv[3])) &&
                   fcntl(atoi(argv[4]), F_GETFD) == 0
               ? 37
               : 4;

  if ((argc != 3 && argc != 5) || !equal(argv[0], "A:\\CHILD.EXE") ||
      !equal(argv[1], "child arguments") || !equal(argv[2], "") || argv[argc])
    return 1;
  if (argc == 5 &&
      (!equal(argv[3], "C:\\two words\\") || !equal(argv[4], "literal\"quote")))
    return 3;
  for (; *envp; ++envp)
    if (equal(*envp, "LLVM_DOS_CHILD=INHERITED"))
      return 37;
  return 2;
}
