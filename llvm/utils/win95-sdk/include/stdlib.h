// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_STDLIB_H
#define __WIN95_SDK_STDLIB_H

#include <stddef.h>

#define _MAX_PATH 260
#define _MAX_DRIVE 3
#define _MAX_DIR 256
#define _MAX_FNAME 256
#define _MAX_EXT 256

#define EXIT_SUCCESS 0
#define EXIT_FAILURE 1
#define MB_CUR_MAX 1

typedef struct { int quot; int rem; } div_t;
typedef struct { long quot; long rem; } ldiv_t;
typedef struct { long long quot; long long rem; } lldiv_t;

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
int __declspec(dllimport) __cdecl abs(int value);
long __declspec(dllimport) __cdecl labs(long value);
div_t __declspec(dllimport) __cdecl div(int numerator, int denominator);
ldiv_t __declspec(dllimport) __cdecl ldiv(long numerator, long denominator);
lldiv_t __cdecl lldiv(long long numerator, long long denominator);
int __declspec(dllimport) __cdecl atoi(const char *string);
long __declspec(dllimport) __cdecl atol(const char *string);
char *__declspec(dllimport) __cdecl _fullpath(char *result, const char *path, size_t count);
void __declspec(dllimport) __cdecl _splitpath(const char *path, char *drive, char *dir, char *name, char *ext);
int __declspec(dllimport) __cdecl _putenv(const char *setting);
char *__declspec(dllimport) __cdecl getenv(const char *name);
double __declspec(dllimport) __cdecl strtod(const char *string, char **end);
long __declspec(dllimport) __cdecl strtol(const char *string, char **end, int base);
unsigned long __declspec(dllimport) __cdecl strtoul(const char *string, char **end, int base);
float __cdecl strtof(const char *string, char **end);
long double __cdecl strtold(const char *string, char **end);
long long __cdecl strtoll(const char *string, char **end, int base);
unsigned long long __cdecl strtoull(const char *string, char **end, int base);
int __declspec(dllimport) __cdecl mbtowc(wchar_t *result, const char *source, size_t count);
int __cdecl atexit(void (*function)(void));
__declspec(noreturn) void __cdecl exit(int status);

#ifdef __cplusplus
}
#endif

#endif
