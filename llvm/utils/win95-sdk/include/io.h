// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_IO_H
#define __WIN95_SDK_IO_H
#include <stdio.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _fileno(FILE *stream);
__declspec(dllimport) intptr_t __cdecl _get_osfhandle(int descriptor);
__declspec(dllimport) int __cdecl _isatty(int descriptor);
static inline int fileno(FILE *stream) { return _fileno(stream); }
#ifdef __cplusplus
}
#endif
#endif
