// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_FCNTL_H
#define __WIN95_SDK_FCNTL_H
#define _O_RDONLY 0x0000
#define _O_WRONLY 0x0001
#define _O_RDWR 0x0002
#define _O_APPEND 0x0008
#define _O_TEMPORARY 0x0040
#define _O_SHORT_LIVED 0x1000
#define _O_SEQUENTIAL 0x0020
#define _O_RANDOM 0x0010
#define _O_NOINHERIT 0x0080
#define _O_CREAT 0x0100
#define _O_TRUNC 0x0200
#define _O_EXCL 0x0400
#define _O_TEXT 0x4000
#define _O_BINARY 0x8000
#include <stddef.h>
#include <stdarg.h>
#ifndef _NO_OLDNAMES
#define O_RDONLY _O_RDONLY
#define O_WRONLY _O_WRONLY
#define O_RDWR _O_RDWR
#define O_APPEND _O_APPEND
#define O_CREAT _O_CREAT
#define O_TRUNC _O_TRUNC
#define O_EXCL _O_EXCL
#define O_TEXT _O_TEXT
#define O_BINARY _O_BINARY
#endif
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _open(const char *path, int flags, ...);
extern __declspec(dllimport) int _fmode;
__declspec(dllimport) int __cdecl _wopen(const wchar_t *path, int flags, ...);
#if !defined(_NO_OLDNAMES) && !defined(open)
static inline int open(const char *path, int flags, ...) {
  if (!(flags & _O_CREAT))
    return _open(path, flags);
  va_list args;
  va_start(args, flags);
  int mode = va_arg(args, int);
  va_end(args);
  return _open(path, flags, mode);
}
#endif
#ifdef __cplusplus
}
#endif
#endif
