// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_ERRNO_H
#define __WIN95_SDK_ERRNO_H

#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int *__cdecl _errno(void);
extern __declspec(dllimport) int _sys_nerr;
#ifdef __cplusplus
}
#endif

#define errno (*_errno())
#define EDOM 33
#define ERANGE 34
#define EINVAL 22
#define ENOMEM 12
#define EBUSY 16
#define EILSEQ 42
#define EIO 5
// The Win95 runtime uses the later Win32 CRT value for this SDK-owned result.
#define ETIMEDOUT 138

#endif
