// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

extern int puts(const char *);
extern char **environ;

enum {
  PADDING_SIZE = 0x100000 + 17,
  OUTPUT_SIZE = 4096 + 97,
};

static const struct {
  unsigned char padding[PADDING_SIZE];
  char greeting[sizeof("Hello from LLVM libc on DOS32")];
} image = {
    .padding = {[0] = 0x35, [PADDING_SIZE - 1] = 0x72},
    .greeting = "Hello from LLVM libc on DOS32",
};

// Force a runtime 64-bit division on i386 and read a zero-initialized object.
static volatile uint64_t numerator = 0x100000001ULL;
static volatile uint64_t divisor = 3;
static volatile unsigned zero;

static int equal(const char *left, const char *right) {
  while (*left && *left == *right) {
    ++left;
    ++right;
  }
  return *left == *right;
}

static int check_startup(int argc, char **argv, char **envp) {
  if (argc != 1 && argc != 5)
    return 4;
  if (!argv || !argv[0] || !equal(argv[0], "A:\\DOSRUN.EXE") || argv[argc])
    return 5;
  if (argc == 5 && (!equal(argv[1], "alpha") || !equal(argv[2], "two words") ||
                    !equal(argv[3], "") || !equal(argv[4], "C:\\DATA\\FILE")))
    return 6;
  if (!envp || environ != envp)
    return 7;
  for (char **env = envp; *env; ++env)
    if (equal(*env, argc == 1 ? "LLVM_DOS_TEST=EMPTY" : "LLVM_DOS_TEST=QUOTED"))
      return 0;
  return 7;
}

int main(int argc, char **argv, char **envp) {
  int startup = check_startup(argc, argv, envp);
  if (startup)
    return startup;

  const volatile unsigned char *padding = image.padding;
  char output[OUTPUT_SIZE + 1];
  if ((uintptr_t)image.greeting <= 0x100000 || (uintptr_t)&zero <= 0x100000 ||
      (uintptr_t)output <= 0x100000 || padding[0] != 0x35 ||
      padding[PADDING_SIZE - 1] != 0x72 || zero != 0 ||
      numerator / divisor != 1431655765ULL)
    return 2;

  for (unsigned i = 0; i < OUTPUT_SIZE; ++i)
    output[i] = 'A' + i % 26;
  output[OUTPUT_SIZE] = '\0';
  if (puts(image.greeting) < 0 || puts(output) < 0)
    return 3;
  return 37;
}
