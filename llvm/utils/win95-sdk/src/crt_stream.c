// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <time.h>

int _fseeki64(FILE *stream, long long offset, int origin) {
  if (offset < LONG_MIN || offset > LONG_MAX) {
    errno = EINVAL;
    return -1;
  }
  return fseek(stream, (long)offset, origin);
}

long long _ftelli64(FILE *stream) { return ftell(stream); }

int __cdecl gmtime_s(struct tm *result, const time_t *timer) {
  if (!result || !timer)
    return EINVAL;
  struct tm *value = gmtime(timer);
  if (!value) {
    *result = (struct tm){-1, -1, -1, -1, -1, -1, -1, -1, -1};
    return EINVAL;
  }
  *result = *value;
  return 0;
}

int __cdecl localtime_s(struct tm *result, const time_t *timer) {
  if (!result || !timer)
    return EINVAL;
  struct tm *value = localtime(timer);
  if (!value) {
    *result = (struct tm){-1, -1, -1, -1, -1, -1, -1, -1, -1};
    return EINVAL;
  }
  *result = *value;
  return 0;
}

int __cdecl rand_s(unsigned int *result) {
  if (!result)
    return EINVAL;
  *result = 0;
  return ENOSYS;
}
