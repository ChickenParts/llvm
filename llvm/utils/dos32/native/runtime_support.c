// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <assert.h>
#include <endian.h>
#include <errno.h>
#include <fenv.h>
#include <fcntl.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

int main(void) {
  char formatted[32];
  fenv_t environment;
  assert(!fegetenv(&environment));
  assert(!fesetround(FE_DOWNWARD) && fegetround() == FE_DOWNWARD);
  assert(!fesetenv(&environment) && fegetround() == FE_TONEAREST);
  assert(llabs(strtoll("-4294967297", NULL, 10)) == 4294967297LL);
  assert(snprintf(formatted, sizeof(formatted), "%" PRIdMAX " %.2f",
                  (intmax_t)-4294967297LL, 1.5) == 16);
  assert(strcmp(formatted, "-4294967297 1.50") == 0);

  time_t epoch = 0;
  assert(gmtime(&epoch)->tm_year == 70);
  struct timespec now;
  assert(timespec_get(&now, TIME_UTC) == TIME_UTC);
  assert(now.tv_nsec >= 0 && now.tv_nsec < 1000000000);
  assert(now.tv_sec > 0);
  assert(BYTE_ORDER == LITTLE_ENDIAN && htobe32(0x11223344U) == 0x44332211U);
  assert(open("NOSUCH.BIN", O_RDONLY) == -1 && errno == ENOENT);
  assert(fileno(stdin) == STDIN_FILENO && fileno(stdout) == STDOUT_FILENO &&
         fileno(stderr) == STDERR_FILENO);
  return puts("DOS32 libc support OK") < 0;
}
