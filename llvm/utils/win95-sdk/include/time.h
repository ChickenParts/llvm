// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_TIME_H
#define __WIN95_SDK_TIME_H

#include <stddef.h>

// MSVCRT40's time and clock interfaces use signed 32-bit values.
typedef long time_t;
typedef long clock_t;
#define CLOCKS_PER_SEC 1000

struct tm {
  int tm_sec;
  int tm_min;
  int tm_hour;
  int tm_mday;
  int tm_mon;
  int tm_year;
  int tm_wday;
  int tm_yday;
  int tm_isdst;
};

struct timespec {
  time_t tv_sec;
  long tv_nsec;
};

#ifdef __cplusplus
extern "C" {
#endif

__declspec(dllimport) clock_t __cdecl clock(void);
__declspec(dllimport) time_t __cdecl time(time_t *result);
__declspec(dllimport) double __cdecl difftime(time_t end, time_t start);
__declspec(dllimport) time_t __cdecl mktime(struct tm *calendar);
__declspec(dllimport) struct tm *__cdecl gmtime(const time_t *timer);
__declspec(dllimport) struct tm *__cdecl localtime(const time_t *timer);
__declspec(dllimport) char *__cdecl asctime(const struct tm *calendar);
__declspec(dllimport) char *__cdecl ctime(const time_t *timer);
__declspec(dllimport) size_t __cdecl strftime(char *buffer, size_t capacity,
                                            const char *format,
                                            const struct tm *calendar);

extern __declspec(dllimport) long _timezone;
__declspec(dllimport) void __cdecl _tzset(void);
#ifndef tzset
static inline void tzset(void) { _tzset(); }
#endif
int __cdecl gmtime_s(struct tm *result, const time_t *timer);
int __cdecl localtime_s(struct tm *result, const time_t *timer);
#ifdef __cplusplus
}
#endif

#endif
