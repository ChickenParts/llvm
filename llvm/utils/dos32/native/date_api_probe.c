// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <time.h>

#define FAIL(n) (printf("FAIL %d\n", (n)), (n))

int main(void) {
  struct tm t = {0};
  t.tm_year = 70;
  t.tm_mon = 0;
  t.tm_mday = 1;
  if (mktime(&t) != 0 || t.tm_wday != 4 || t.tm_yday || t.tm_isdst)
    return FAIL(1);
  t = (struct tm){0};
  t.tm_year = 70;
  t.tm_mday = 1;
  t.tm_sec = -1;
  errno = 0;
  if (mktime(&t) != -1 || errno || t.tm_year != 69 || t.tm_mon != 11 ||
      t.tm_mday != 31 || t.tm_hour != 23 || t.tm_min != 59 || t.tm_sec != 59)
    return FAIL(2);
  t = (struct tm){0};
  t.tm_year = 100;
  t.tm_mon = 1;
  t.tm_mday = 29;
  if (mktime(&t) != 951782400LL || t.tm_wday != 2 || t.tm_yday != 59)
    return FAIL(3);
  t = (struct tm){0};
  t.tm_year = 70;
  t.tm_mday = 1;
  t.tm_min = INT_MAX;
  time_t got = mktime(&t);
  if (got != (time_t)INT_MAX * 60) {
    printf("got=%lld expected=%lld errno=%d year=%d mon=%d day=%d\n",
           (long long)got, (long long)((time_t)INT_MAX * 60), errno, t.tm_year,
           t.tm_mon, t.tm_mday);
    return FAIL(4);
  }
  t = (struct tm){0};
  t.tm_year = 70;
  t.tm_mday = 1;
  t.tm_hour = INT_MIN;
  if (mktime(&t) != (time_t)INT_MIN * 3600)
    return FAIL(5);
  t = (struct tm){0};
  t.tm_year = INT_MIN;
  t.tm_mday = 1;
  if (mktime(&t) != -67768040609740800LL || t.tm_year != INT_MIN || t.tm_mon ||
      t.tm_mday != 1)
    return FAIL(6);
  t = (struct tm){0};
  t.tm_year = INT_MAX;
  t.tm_mday = 1;
  if (mktime(&t) != 67768036160140800LL || t.tm_year != INT_MAX || t.tm_mon ||
      t.tm_mday != 1)
    return FAIL(7);
  t = (struct tm){0};
  t.tm_year = INT_MIN;
  t.tm_mday = 0;
  errno = 0;
  if (mktime(&t) != (time_t)-1 || errno != EOVERFLOW)
    return FAIL(8);
  t = (struct tm){0};
  t.tm_year = 70;
  t.tm_mon = -1;
  t.tm_mday = 32;
  t.tm_isdst = 1;
  if (mktime(&t) != 0 || t.tm_year != 70 || t.tm_mon || t.tm_mday != 1 ||
      t.tm_isdst)
    return FAIL(10);
  t = (struct tm){0};
  t.tm_year = -6001900;
  t.tm_mday = 1;
  if (mktime(&t) != -189403879219200LL || t.tm_year != -6001900 || t.tm_mon ||
      t.tm_mday != 1)
    return FAIL(11);
  t = (struct tm){0};
  t.tm_year = INT_MAX;
  t.tm_mday = 367;
  errno = 0;
  if (mktime(&t) != (time_t)-1 || errno != EOVERFLOW)
    return FAIL(13);
  if (difftime((time_t)INT64_MAX, (time_t)INT64_MIN) !=
          18446744073709551616.0 ||
      difftime((time_t)INT64_MIN, (time_t)INT64_MAX) !=
          -18446744073709551616.0 ||
      difftime((time_t)INT64_MAX, (time_t)INT64_MAX - 1) != 1.0 ||
      difftime(10, 12) != -2.0)
    return FAIL(9);
  // Independent proleptic Gregorian dates, generated with Ruby Date.
  static const struct {
    int year, month, day;
    time_t seconds;
    int wday, yday;
  } cases[] = {
      {-1900, 1, 29, -62162121600LL, 2, 59},
      {-1901, 2, 1, -62193657600LL, 1, 59},
      {-2300, 1, 29, -74784902400LL, 2, 59},
      {-2000, 2, 1, -65317795200LL, 4, 59},
      {-6001901, 11, 31, -189403879305600LL, 5, 364},
      {-300, 1, 29, -11670998400LL, 2, 59},
      {0, 2, 1, -2203891200LL, 4, 59},
      {100, 1, 29, 951782400LL, 2, 59},
      {200, 2, 1, 4107542400LL, 1, 59},
      {9998100, 0, 1, 315507352780800LL, 6, 0},
      {INT_MIN, 11, 31, -67768040578204800LL, 5, 365},
      {INT_MAX, 11, 31, 67768036191590400LL, 3, 364},
  };
  for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
    t = (struct tm){0};
    t.tm_year = cases[i].year;
    t.tm_mon = cases[i].month;
    t.tm_mday = cases[i].day;
    if (mktime(&t) != cases[i].seconds || t.tm_year != cases[i].year ||
        t.tm_mon != cases[i].month || t.tm_mday != cases[i].day ||
        t.tm_wday != cases[i].wday || t.tm_yday != cases[i].yday) {
      printf("calendar vector %u failed\n", i);
      return FAIL(12);
    }
  }
  puts("DOS32 DATE API PASS");

  return 37;
}
