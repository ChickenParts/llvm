// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

static int equal(const char *left, const char *right) {
  while (*left && *left == *right) {
    ++left;
    ++right;
  }
  return *left == *right;
}

int main(int argc, char **argv, char **envp) {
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
