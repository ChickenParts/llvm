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

__declspec(dllimport) char *__cdecl strchr(const char *string, int character);
__declspec(dllimport) char *__cdecl strpbrk(const char *string, const char *accept);
__declspec(dllimport) char *__cdecl strstr(const char *string, const char *needle);
__declspec(dllimport) char *__cdecl strncpy(char *destination, const char *source, size_t count);
__declspec(dllimport) int __cdecl _strnicmp(const char *left, const char *right, size_t count);
__declspec(dllimport) int __cdecl _stricmp(const char *left, const char *right);
__declspec(dllimport) char *__cdecl _strdup(const char *source);
#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* __WIN95_SDK_STRING_H */
