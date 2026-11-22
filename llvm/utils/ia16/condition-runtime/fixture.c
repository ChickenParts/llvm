/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <stdlib.h>
#include <string.h>

struct aligned_case_4 {
  unsigned char before;
  unsigned char bytes[3] __attribute__((aligned(4)));
  unsigned char after;
};
struct aligned_case_8 {
  unsigned char before;
  unsigned char bytes[3] __attribute__((aligned(8)));
  unsigned char after;
};
struct aligned_case_16 {
  unsigned char before;
  unsigned char bytes[3] __attribute__((aligned(16)));
  unsigned char after;
};

static volatile struct aligned_case_4 aligned_init_4 = {
    0x31, {0x42, 0x53, 0x64}, 0x75};
static volatile struct aligned_case_4 aligned_zero_4;
static volatile struct aligned_case_8 aligned_init_8 = {
    0x31, {0x42, 0x53, 0x64}, 0x75};
static volatile struct aligned_case_8 aligned_zero_8;
static volatile struct aligned_case_16 aligned_init_16 = {
    0x31, {0x42, 0x53, 0x64}, 0x75};
static volatile struct aligned_case_16 aligned_zero_16;
static __near volatile struct aligned_case_4 near_zero_4;
static __near volatile struct aligned_case_8 near_zero_8;
static __near volatile struct aligned_case_16 near_zero_16;

#define ALIGNED_ADDRESS(p, n)                                                 \
  (alignment_address = (unsigned long)(p),                                    \
   !(alignment_address & ((n) - 1)))
#define CHECK_ZERO_CASE(obj, n)                                               \
  do {                                                                        \
    if (!ALIGNED_ADDRESS((obj).bytes, n) || (obj).before || (obj).bytes[0] || \
        (obj).bytes[1] || (obj).bytes[2] || (obj).after)                      \
      return 0;                                                               \
    (obj).before = 0x19;                                                      \
    (obj).bytes[0] = 0x2a;                                                    \
    (obj).bytes[1] = 0x3b;                                                    \
    (obj).bytes[2] = 0x4c;                                                    \
    (obj).after = 0x5d;                                                       \
    if ((obj).before != 0x19 || (obj).bytes[0] != 0x2a ||                     \
        (obj).bytes[1] != 0x3b || (obj).bytes[2] != 0x4c ||                   \
        (obj).after != 0x5d)                                                  \
      return 0;                                                               \
  } while (0)
#define CHECK_INIT_CASE(n)                                                    \
  do {                                                                        \
    if (!ALIGNED_ADDRESS(aligned_init_##n.bytes, n) ||                        \
        aligned_init_##n.before != 0x31 ||                                    \
        aligned_init_##n.bytes[0] != 0x42 ||                                  \
        aligned_init_##n.bytes[1] != 0x53 ||                                  \
        aligned_init_##n.bytes[2] != 0x64 ||                                  \
        aligned_init_##n.after != 0x75)                                       \
      return 0;                                                               \
    CHECK_ZERO_CASE(aligned_zero_##n, n);                                     \
  } while (0)

static int check_static_alignment(void) {
  volatile unsigned long alignment_address;
  CHECK_INIT_CASE(4);
  CHECK_INIT_CASE(8);
  CHECK_INIT_CASE(16);
  CHECK_ZERO_CASE(near_zero_4, 4);
  CHECK_ZERO_CASE(near_zero_8, 8);
  CHECK_ZERO_CASE(near_zero_16, 16);
  return 1;
}

extern char **environ;
extern char **__argv;

int main(int argc, char **argv, char **envp) {
  if (!check_static_alignment())
    return 23;

#ifdef SEPARATE_CHECKS
  if (argc != 3)
    return 40;
  if (!argv[0])
    return 41;
  if (!argv[0][0])
    return 42;
  if (argv[3])
    return 43;
  if (strcmp(argv[1], "alpha"))
    return 44;
  if (strcmp(argv[2], "two words"))
    return 45;
  if (envp != environ)
    return 46;
  if (argv != __argv)
    return 47;
  if (!getenv("I276"))
    return 48;
  if (strcmp(getenv("I276"), "runtime"))
    return 49;
#else
  if (argc != 3 || !argv[0] || !argv[0][0] || argv[3] ||
      strcmp(argv[1], "alpha") || strcmp(argv[2], "two words") ||
      envp != environ || argv != __argv || !getenv("I276") ||
      strcmp(getenv("I276"), "runtime"))
    return 10;
#endif
  return 0;
}
