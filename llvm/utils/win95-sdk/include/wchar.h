// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WCHAR_H
#define __WIN95_SDK_WCHAR_H

#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <time.h>

// The restartable conversion interfaces are SDK-owned rather than MSVCRT40
// ABI types. Zero initialization represents the initial conversion state.
typedef struct {
  uint32_t __field1;
  uint8_t __field2;
  uint8_t __field3;
  uint8_t __field4;
} mbstate_t;
#define __LLVM_WIN95_SDK_MBSTATE_ABI 1
typedef __WINT_TYPE__ wint_t;
#define WEOF ((wint_t)-1)

#ifdef __cplusplus
extern "C" {
#endif

__declspec(dllimport) size_t __cdecl wcslen(const wchar_t *string);
__declspec(dllimport) int __cdecl wcscmp(const wchar_t *left, const wchar_t *right);
__declspec(dllimport) int __cdecl wcsncmp(const wchar_t *left, const wchar_t *right, size_t count);
__declspec(dllimport) wchar_t *__cdecl wcschr(const wchar_t *string, wchar_t character);
__declspec(dllimport) wchar_t *__cdecl wcsrchr(const wchar_t *string, wchar_t character);
__declspec(dllimport) wchar_t *__cdecl wcspbrk(const wchar_t *string, const wchar_t *accept);
__declspec(dllimport) wchar_t *__cdecl wcsstr(const wchar_t *string, const wchar_t *substring);
__declspec(dllimport) long __cdecl wcstol(const wchar_t *string, wchar_t **end, int base);
__declspec(dllimport) unsigned long __cdecl wcstoul(const wchar_t *string, wchar_t **end, int base);
__declspec(dllimport) double __cdecl wcstod(const wchar_t *string, wchar_t **end);
long long wcstoll(const wchar_t *string, wchar_t **end, int base);
unsigned long long wcstoull(const wchar_t *string, wchar_t **end, int base);
float wcstof(const wchar_t *string, wchar_t **end);
long double wcstold(const wchar_t *string, wchar_t **end);
wchar_t *wmemchr(const wchar_t *buffer, wchar_t character, size_t count);
int wmemcmp(const wchar_t *left, const wchar_t *right, size_t count);
wchar_t *wmemcpy(wchar_t *destination, const wchar_t *source, size_t count);
wchar_t *wmemmove(wchar_t *destination, const wchar_t *source, size_t count);
wchar_t *wmemset(wchar_t *destination, wchar_t value, size_t count);
size_t mbrtowc(wchar_t *result, const char *string, size_t count, mbstate_t *state);
size_t wcrtomb(char *result, wchar_t character, mbstate_t *state);
size_t mbrlen(const char *string, size_t count, mbstate_t *state);
size_t mbsrtowcs(wchar_t *destination, const char **source, size_t count, mbstate_t *state);
size_t wcsrtombs(char *destination, const wchar_t **source, size_t count, mbstate_t *state);
int mbsinit(const mbstate_t *state);
int wctob(wint_t character);
wint_t btowc(int character);
__declspec(dllimport) wint_t __cdecl fgetwc(FILE *stream);
__declspec(dllimport) wint_t __cdecl getwc(FILE *stream);
__declspec(dllimport) wint_t __cdecl putwc(wchar_t character, FILE *stream);
__declspec(dllimport) wint_t __cdecl fputwc(wchar_t character, FILE *stream);
__declspec(dllimport) wint_t __cdecl ungetwc(wint_t character, FILE *stream);
__declspec(dllimport) FILE *__cdecl _wfopen(const wchar_t *path, const wchar_t *mode);
__declspec(dllimport) int __cdecl wcscoll(const wchar_t *left, const wchar_t *right);
__declspec(dllimport) size_t __cdecl wcsxfrm(wchar_t *destination, const wchar_t *source, size_t count);
size_t mbsnrtowcs(wchar_t *, const char **, size_t, size_t, mbstate_t *);
size_t wcsnrtombs(char *, const wchar_t **, size_t, size_t, mbstate_t *);

__declspec(dllimport) wchar_t *__cdecl wcscpy(wchar_t *destination, const wchar_t *source);
__declspec(dllimport) wchar_t *__cdecl wcsncpy(wchar_t *destination, const wchar_t *source, size_t count);
__declspec(dllimport) wchar_t *__cdecl wcscat(wchar_t *destination, const wchar_t *source);
__declspec(dllimport) wchar_t *__cdecl wcsncat(wchar_t *destination, const wchar_t *source, size_t count);
__declspec(dllimport) wchar_t *__cdecl _wcsdup(const wchar_t *source);
__declspec(dllimport) int __cdecl _wcsicmp(const wchar_t *left, const wchar_t *right);
__declspec(dllimport) int __cdecl _wcsnicmp(const wchar_t *left, const wchar_t *right, size_t count);
__declspec(dllimport) FILE *__cdecl _wfsopen(const wchar_t *path, const wchar_t *mode, int share);
#ifdef __cplusplus
}
#endif

#endif
