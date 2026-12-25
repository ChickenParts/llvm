// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_IO_H
#define __WIN95_SDK_IO_H
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _fileno(FILE *stream);
__declspec(dllimport) intptr_t __cdecl _get_osfhandle(int descriptor);
__declspec(dllimport) int __cdecl _isatty(int descriptor);
__declspec(dllimport) int __cdecl _chsize(int descriptor, long size);
__declspec(dllimport) int __cdecl _close(int descriptor);
__declspec(dllimport) int __cdecl _read(int descriptor, void *data, unsigned int size);
__declspec(dllimport) int __cdecl _write(int descriptor, const void *data, unsigned int size);
__declspec(dllimport) int __cdecl _setmode(int descriptor, int mode);
__declspec(dllimport) int __cdecl _unlink(const char *path);
__declspec(dllimport) long __cdecl _lseek(int descriptor, long offset, int origin);
__declspec(dllimport) int __cdecl _dup(int descriptor);
__declspec(dllimport) int __cdecl _dup2(int source, int destination);
static inline int fileno(FILE *stream) { return _fileno(stream); }
#ifdef __cplusplus
}
#endif
#endif
