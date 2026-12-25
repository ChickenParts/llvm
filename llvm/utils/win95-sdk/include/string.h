// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_STRING_H
#define __WIN95_SDK_STRING_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

__declspec(dllimport) void *memcpy(void *destination, const void *source,
                                   size_t count) __attribute__((cdecl));
__declspec(dllimport) void *memmove(void *destination, const void *source,
                                    size_t count) __attribute__((cdecl));
__declspec(dllimport) void *memset(void *destination, int value,
                                   size_t count) __attribute__((cdecl));
__declspec(dllimport) int memcmp(const void *left, const void *right,
                                 size_t count) __attribute__((cdecl));
__declspec(dllimport) size_t strlen(const char *string) __attribute__((cdecl));
__declspec(dllimport) int strcmp(const char *left, const char *right)
    __attribute__((cdecl));
__declspec(dllimport) char *strerror(int error) __attribute__((cdecl));
__declspec(dllimport) void *memchr(const void *buffer, int value, size_t count)
    __attribute__((cdecl));
__declspec(dllimport) int strcoll(const char *left, const char *right)
    __attribute__((cdecl));
__declspec(dllimport) size_t strxfrm(char *destination, const char *source, size_t count)
    __attribute__((cdecl));

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* __WIN95_SDK_STRING_H */
