// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_ERRNO_H
#define __WIN95_SDK_ERRNO_H

#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int *__cdecl _errno(void);
__declspec(dllimport) unsigned long *__cdecl __doserrno(void);
extern __declspec(dllimport) int _sys_nerr;
#ifdef __cplusplus
}
#endif

#define errno (*_errno())
#define _doserrno (*__doserrno())
// These are the original Win32 CRT errno values. Defining the actual ABI
// values prevents libc++ from synthesizing its own fallback error numbers.
#define EPERM 1
#define ENOENT 2
#define ESRCH 3
#define EINTR 4
#define EIO 5
#define ENXIO 6
#define E2BIG 7
#define ENOEXEC 8
#define EBADF 9
#define ECHILD 10
#define EAGAIN 11
#define ENOMEM 12
#define EACCES 13
#define EFAULT 14
#define EBUSY 16
#define EEXIST 17
#define EXDEV 18
#define ENODEV 19
#define ENOTDIR 20
#define EISDIR 21
#define EINVAL 22
#define ENFILE 23
#define EMFILE 24
#define ENOTTY 25
#define EFBIG 27
#define ENOSPC 28
#define ESPIPE 29
#define EROFS 30
#define EMLINK 31
#define EPIPE 32
#define EDOM 33
#define ERANGE 34
#define EDEADLK 36
#define ENAMETOOLONG 38
#define ENOLCK 39
#define ENOSYS 40
#define ENOTEMPTY 41
#define EILSEQ 42
// The Win95 runtime uses the later Win32 CRT value for this SDK-owned result.
#define ELOOP 114
#define ENOTSUP 129
#define EOVERFLOW 132
#define ETIMEDOUT 138

#endif
