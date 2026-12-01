//===-- mingw-snprintf.c - Chicago bounded integer and float formatting ---===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdarg.h>
#include <stddef.h>

// The LLVM libc overlay supplies this C99 implementation.
extern int __cdecl vsnprintf(char *, size_t, const char *, va_list);

int __cdecl __mingw_snprintf(char *buffer, size_t size, const char *format,
                             ...) {
  va_list args;
  va_start(args, format);
  int result = vsnprintf(buffer, size, format, args);
  va_end(args);
  return result;
}
