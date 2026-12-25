// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_SYS_UTIME_H
#define __WIN95_SDK_SYS_UTIME_H
#include <time.h>
struct _utimbuf {
  time_t actime;
  time_t modtime;
};
#ifndef _NO_OLDNAMES
#define utimbuf _utimbuf
#define utime _utime
#endif
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _utime(const char *path,
                                         struct _utimbuf *times);
__declspec(dllimport) int __cdecl _wutime(const wchar_t *path,
                                          struct _utimbuf *times);
#ifdef __cplusplus
}
#endif
#endif
