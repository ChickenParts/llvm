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
typedef long long fpos_t;

#define EOF (-1)
#define BUFSIZ 512
#define _IOFBF 0
#define _IOLBF 0x0040
#define _IONBF 0x0004

#ifdef __cplusplus
extern "C" {
#endif

extern __declspec(dllimport) FILE _iob[];
int __declspec(dllimport) __cdecl fflush(FILE *stream);
int __declspec(dllimport) __cdecl printf(const char *format, ...);
int __declspec(dllimport) __cdecl putchar(int character);
int __declspec(dllimport) __cdecl puts(const char *string);
int __declspec(dllimport) __cdecl fprintf(FILE *stream, const char *format, ...);
int __declspec(dllimport) __cdecl vfprintf(FILE *stream, const char *format,
                                          va_list args);
int __cdecl snprintf(char *buffer, size_t capacity, const char *format, ...);
int __cdecl vsnprintf(char *buffer, size_t capacity, const char *format,
                      va_list args);
int __declspec(dllimport) __cdecl fputs(const char *string, FILE *stream);
size_t __declspec(dllimport) __cdecl fwrite(const void *buffer, size_t size,
                                           size_t count, FILE *stream);
size_t __declspec(dllimport) __cdecl fread(void *buffer, size_t size,
                                          size_t count, FILE *stream);
__declspec(dllimport) FILE * __cdecl fopen(const char *path, const char *mode);
int __declspec(dllimport) __cdecl fclose(FILE *stream);
int __declspec(dllimport) __cdecl feof(FILE *stream);
int __declspec(dllimport) __cdecl ferror(FILE *stream);
int __declspec(dllimport) __cdecl fputc(int character, FILE *stream);
int __declspec(dllimport) __cdecl fgetc(FILE *stream);
int __declspec(dllimport) __cdecl getc(FILE *stream);
int __declspec(dllimport) __cdecl putc(int character, FILE *stream);
__declspec(dllimport) char * __cdecl fgets(char *buffer, int size, FILE *stream);
int __declspec(dllimport) __cdecl ungetc(int character, FILE *stream);
void __declspec(dllimport) __cdecl clearerr(FILE *stream);
void __declspec(dllimport) __cdecl rewind(FILE *stream);
int __declspec(dllimport) __cdecl fgetpos(FILE *stream, fpos_t *position);
int __declspec(dllimport) __cdecl fsetpos(FILE *stream, const fpos_t *position);
void __declspec(dllimport) __cdecl setbuf(FILE *stream, char *buffer);
int __declspec(dllimport) __cdecl setvbuf(FILE *stream, char *buffer, int mode, size_t size);
__declspec(dllimport) FILE * __cdecl freopen(const char *path, const char *mode, FILE *stream);
__declspec(dllimport) FILE * __cdecl tmpfile(void);
__declspec(dllimport) FILE * __cdecl _fdopen(int descriptor, const char *mode);
__declspec(dllimport) int __cdecl _fileno(FILE *stream);
#ifndef __WIN95_SDK_FILENO_DEFINED
#define __WIN95_SDK_FILENO_DEFINED
#ifndef fileno
static inline int fileno(FILE *stream) { return _fileno(stream); }
#endif
#endif
#ifndef fdopen
static inline FILE *fdopen(int descriptor, const char *mode) { return _fdopen(descriptor, mode); }
#endif
__declspec(dllimport) char * __cdecl tmpnam(char *buffer);
int __cdecl _fseeki64(FILE *stream, long long offset, int origin);
long long __cdecl _ftelli64(FILE *stream);
int asprintf(char **result, const char *format, ...);
int vasprintf(char **result, const char *format, va_list args);
__declspec(dllimport) int __cdecl fscanf(FILE *stream, const char *format, ...);
int sscanf(const char *source, const char *format, ...);
int vsscanf(const char *source, const char *format, va_list args);
int __declspec(dllimport) __cdecl fseek(FILE *stream, long offset, int origin);
long __declspec(dllimport) __cdecl ftell(FILE *stream);
int __declspec(dllimport) __cdecl remove(const char *path);
int __declspec(dllimport) __cdecl rename(const char *oldPath, const char *newPath);

__declspec(dllimport) int __cdecl sprintf(char *buffer, const char *format, ...);
__declspec(dllimport) int __cdecl vsprintf(char *buffer, const char *format, va_list args);
__declspec(dllimport) void __cdecl perror(const char *message);

__declspec(dllimport) int __cdecl _snprintf(char *buffer, size_t capacity, const char *format, ...);
__declspec(dllimport) int __cdecl _vsnprintf(char *buffer, size_t capacity, const char *format, va_list args);
__declspec(dllimport) FILE *__cdecl _wfsopen(const wchar_t *path, const wchar_t *mode, int share);
__declspec(dllimport) int __cdecl _wrename(const wchar_t *old_path, const wchar_t *new_path);
__declspec(dllimport) int __cdecl _wremove(const wchar_t *path);
__declspec(dllimport) FILE *__cdecl _wfreopen(const wchar_t *path, const wchar_t *mode, FILE *stream);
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
