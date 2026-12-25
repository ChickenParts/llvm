// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_SYS_STAT_H
#define __WIN95_SDK_SYS_STAT_H
#include <sys/types.h>
#include <time.h>
#define _S_IFMT 0xf000
#define _S_IFDIR 0x4000
#define _S_IFCHR 0x2000
#define _S_IFIFO 0x1000
#define _S_IFREG 0x8000
#define _S_IREAD 0x0100
#define _S_IWRITE 0x0080
#define _S_IEXEC 0x0040
struct _stat {
  _dev_t st_dev;
  _ino_t st_ino;
  unsigned short st_mode;
  short st_nlink, st_uid, st_gid;
  _dev_t st_rdev;
  _off_t st_size;
  time_t st_atime, st_mtime, st_ctime;
};
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _stat(const char *path, struct _stat *status);
__declspec(dllimport) int __cdecl _fstat(int descriptor, struct _stat *status);
#ifdef __cplusplus
}
#endif
#endif
