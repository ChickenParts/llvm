// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <limits.h>
#include <stdio.h>

int _fseeki64(FILE *stream, long long offset, int origin) {
  if (offset < LONG_MIN || offset > LONG_MAX) {
    errno = EINVAL;
    return -1;
  }
  return fseek(stream, (long)offset, origin);
}

long long _ftelli64(FILE *stream) { return ftell(stream); }
