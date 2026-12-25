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
#define S_IFMT _S_IFMT
#define S_IFDIR _S_IFDIR
#define S_IFCHR _S_IFCHR
#define S_IFIFO _S_IFIFO
#define S_IFREG _S_IFREG
#define S_IREAD _S_IREAD
#define S_IWRITE _S_IWRITE
#define S_IEXEC _S_IEXEC
#define S_ISDIR(mode) (((mode) & S_IFMT) == S_IFDIR)
#define S_ISREG(mode) (((mode) & S_IFMT) == S_IFREG)
#define S_ISCHR(mode) (((mode) & S_IFMT) == S_IFCHR)
#ifndef _NO_OLDNAMES
#define stat _stat
#define fstat _fstat
#define umask _umask
#endif
#define _stat32 _stat
struct _stat {
  _dev_t st_dev;
  _ino_t st_ino;
  unsigned short st_mode;
  short st_nlink, st_uid, st_gid;
  _dev_t st_rdev;
  _off_t st_size;
  time_t st_atime, st_mtime, st_ctime;
};
struct _stat64 {
  _dev_t st_dev;
  _ino_t st_ino;
  unsigned short st_mode;
  short st_nlink, st_uid, st_gid;
  _dev_t st_rdev;
  long long st_size, st_atime, st_mtime, st_ctime;
};
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _stat(const char *path, struct _stat *status);
__declspec(dllimport) int __cdecl _fstat(int descriptor, struct _stat *status);
__declspec(dllimport) int __cdecl _wstat(const wchar_t *path, struct _stat *status);
__declspec(dllimport) int __cdecl _umask(int mode);
#ifdef __cplusplus
}
#endif
#endif
