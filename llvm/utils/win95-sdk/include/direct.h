// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_DIRECT_H
#define __WIN95_SDK_DIRECT_H
#include <stddef.h>
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _chdir(const char *path);
__declspec(dllimport) int __cdecl _mkdir(const char *path);
__declspec(dllimport) int __cdecl _rmdir(const char *path);
__declspec(dllimport) char *__cdecl _getcwd(char *buffer, int size);
__declspec(dllimport) int __cdecl _wrmdir(const wchar_t *path);
__declspec(dllimport) int __cdecl _wmkdir(const wchar_t *path);
#ifdef __cplusplus
}
#endif
#endif
