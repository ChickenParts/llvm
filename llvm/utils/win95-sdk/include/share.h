// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_SHARE_H
#define __WIN95_SDK_SHARE_H
#define _SH_DENYRW 0x10
#define _SH_DENYWR 0x20
#define _SH_DENYRD 0x30
#define _SH_DENYNO 0x40
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _sopen(const char *path, int flags, int share,
                                         ...);
__declspec(dllimport) int __cdecl _wsopen(const wchar_t *path, int flags, int share, ...);
#ifdef __cplusplus
}
#endif
#endif
