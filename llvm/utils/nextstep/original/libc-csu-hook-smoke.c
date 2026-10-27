// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
/* Test-only hook for the original CSU, not an Objective-C runtime. */
#include <defaults/defaults.h>
#include <bsd/libc.h>

#if !defined(EXPECTED_OBJC_INIT_COUNT) || \
    (EXPECTED_OBJC_INIT_COUNT != 0 && EXPECTED_OBJC_INIT_COUNT != 1)
#error EXPECTED_OBJC_INIT_COUNT must be 0 or 1
#endif

volatile int objc_init_count;

void _objcInit(void)
{
  ++objc_init_count;
}

int main(int argc, char **argv, char **envp)
{
  if (objc_init_count != EXPECTED_OBJC_INIT_COUNT) {
    puts("FAIL: CSU Objective-C hook count");
    return 1;
  }
  if (argc < 1 || !argv || !argv[0] || argv[argc] ||
      NXArgc != argc || NXArgv != argv || !envp || environ != envp) {
    puts("FAIL: CSU arguments or environment");
    return 2;
  }
  puts("PASS: CSU startup hook and arguments");
  return 0;
}
