// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_STDIO_H
#define __WIN95_SDK_STDIO_H

#include <stddef.h>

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

extern __declspec(dllimport) FILE _iob[];
int __declspec(dllimport) __cdecl fflush(FILE *stream);
int __declspec(dllimport) __cdecl printf(const char *format, ...);

#define stdin (&_iob[0])
#define stdout (&_iob[1])
#define stderr (&_iob[2])

#endif
