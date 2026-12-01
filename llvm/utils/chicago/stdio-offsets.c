//===-- stdio-offsets.c - Chicago legacy stdio offsets -------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <errno.h>
#include <limits.h>
#include <stdio.h>

static int __cdecl chicago_fseeki64(FILE *file, long long offset, int origin) {
  if (!file || offset < LONG_MIN || offset > LONG_MAX ||
      (origin != SEEK_SET && origin != SEEK_CUR && origin != SEEK_END)) {
    errno = EINVAL;
    return -1;
  }
  return fseek(file, (long)offset, origin);
}

static long long __cdecl chicago_ftelli64(FILE *file) {
  if (!file) {
    errno = EINVAL;
    return -1;
  }
  return ftell(file);
}

// Satisfy the IAT references emitted by the MinGW stdio declarations.
int (__cdecl *const _imp___fseeki64)(FILE *, long long, int) = chicago_fseeki64;
long long (__cdecl *const _imp___ftelli64)(FILE *) = chicago_ftelli64;
