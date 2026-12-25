// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_STRINGS_H
#define __WIN95_SDK_STRINGS_H
#include <string.h>
static inline int strcasecmp(const char *a, const char *b) {
  return _stricmp(a, b);
}
static inline int strncasecmp(const char *a, const char *b, size_t n) {
  return _strnicmp(a, b, n);
}
#endif
