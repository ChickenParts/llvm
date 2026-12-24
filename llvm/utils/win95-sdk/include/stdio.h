// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_STDIO_H
#define __WIN95_SDK_STDIO_H

#include <stddef.h>
#include <stdarg.h>

typedef struct __win95_FILE {
  char *_ptr;
  int _cnt;
  char *_base;
  int _flag;
  int _file;
  int _charbuf;
  int _bufsiz;
  char *_tmpfname;
} FILE;

#define EOF (-1)

#ifdef __cplusplus
extern "C" {
#endif

extern __declspec(dllimport) FILE _iob[];
int __declspec(dllimport) __cdecl fflush(FILE *stream);
int __declspec(dllimport) __cdecl printf(const char *format, ...);
int __declspec(dllimport) __cdecl puts(const char *string);
int __declspec(dllimport) __cdecl fprintf(FILE *stream, const char *format, ...);
int __declspec(dllimport) __cdecl vfprintf(FILE *stream, const char *format,
                                          va_list args);
int __declspec(dllimport) __cdecl fputs(const char *string, FILE *stream);
size_t __declspec(dllimport) __cdecl fwrite(const void *buffer, size_t size,
                                           size_t count, FILE *stream);
size_t __declspec(dllimport) __cdecl fread(void *buffer, size_t size,
                                          size_t count, FILE *stream);
FILE *__declspec(dllimport) __cdecl fopen(const char *path, const char *mode);
int __declspec(dllimport) __cdecl fclose(FILE *stream);
int __declspec(dllimport) __cdecl fseek(FILE *stream, long offset, int origin);
long __declspec(dllimport) __cdecl ftell(FILE *stream);

#ifdef __cplusplus
}
#endif

#define SEEK_SET 0
#define SEEK_CUR 1
#define SEEK_END 2

#define stdin (&_iob[0])
#define stdout (&_iob[1])
#define stderr (&_iob[2])

#endif
