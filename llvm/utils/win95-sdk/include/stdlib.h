// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_STDLIB_H
#define __WIN95_SDK_STDLIB_H

#include <stddef.h>

#define EXIT_SUCCESS 0
#define EXIT_FAILURE 1

#ifdef __cplusplus
extern "C" {
#endif

void *__declspec(dllimport) __cdecl malloc(size_t size);
void __declspec(dllimport) __cdecl free(void *ptr);
void *__declspec(dllimport) __cdecl calloc(size_t count, size_t size);
void *__declspec(dllimport) __cdecl realloc(void *ptr, size_t size);
void *__cdecl _aligned_malloc(size_t size, size_t alignment);
void __cdecl _aligned_free(void *ptr);
__declspec(dllimport) __declspec(noreturn) void __cdecl abort(void);
int __cdecl atexit(void (*function)(void));
__declspec(noreturn) void __cdecl exit(int status);

#ifdef __cplusplus
}
#endif

#endif
