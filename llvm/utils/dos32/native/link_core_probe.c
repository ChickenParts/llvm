// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <math.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <wchar.h>
__attribute__((noinline)) static int checked_frame(const char *input) {
  volatile char bytes[32];
  bytes[0] = input[0];
  bytes[31] = input[1];
  return bytes[0] + bytes[31];
}
int main(void) {
  wchar_t text[] = L"DOS32";
  if (wcslen(text) != 5 || wcslen(L"") != 0)
    return 1;
  if (trunc(2.75) != 2.0 || trunc(-2.75) != -2.0 || trunc(0.5) != 0.0)
    return 2;
  time_t t = 946684800;
  struct tm utc, local;
  tzset();
  if (!gmtime_r(&t, &utc) || !localtime_r(&t, &local) ||
      utc.tm_year != local.tm_year || utc.tm_mon != local.tm_mon ||
      utc.tm_mday != local.tm_mday || utc.tm_hour != local.tm_hour ||
      utc.tm_min != local.tm_min || utc.tm_sec != local.tm_sec)
    return 3;
  if (checked_frame("AB") != 'A' + 'B')
    return 4;
  if (timezone != 0 || daylight != 0 || !tzname[0] || !tzname[1] ||
      strcmp(tzname[0], "UTC") != 0 || strcmp(tzname[1], "UTC") != 0)
    return 5;
  puts("DOS32 LINK CORE PASS");
  return 37;
}
