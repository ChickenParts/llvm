// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_STDLIB_H
#define __WIN95_SDK_STDLIB_H

#include <stddef.h>

#define EXIT_SUCCESS 0
#define EXIT_FAILURE 1

void *__declspec(dllimport) __cdecl malloc(size_t size);
void __declspec(dllimport) __cdecl free(void *ptr);
int __cdecl atexit(void (*function)(void));
_Noreturn void __cdecl exit(int status);

#endif
