// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_IO_H
#define __WIN95_SDK_IO_H
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _fileno(FILE *stream);
__declspec(dllimport) intptr_t __cdecl _get_osfhandle(int descriptor);
__declspec(dllimport) int __cdecl _isatty(int descriptor);
__declspec(dllimport) int __cdecl _chsize(int descriptor, long size);
__declspec(dllimport) int __cdecl _close(int descriptor);
__declspec(dllimport) int __cdecl _read(int descriptor, void *data, unsigned int size);
__declspec(dllimport) int __cdecl _write(int descriptor, const void *data, unsigned int size);
__declspec(dllimport) int __cdecl _setmode(int descriptor, int mode);
__declspec(dllimport) int __cdecl _unlink(const char *path);
__declspec(dllimport) long __cdecl _lseek(int descriptor, long offset, int origin);
__declspec(dllimport) int __cdecl _dup(int descriptor);
__declspec(dllimport) int __cdecl _dup2(int source, int destination);

__declspec(dllimport) long long __cdecl _lseeki64(int descriptor, long long offset, int origin);
__declspec(dllimport) int __cdecl _access(const char *path, int mode);
__declspec(dllimport) int __cdecl _chmod(const char *path, int mode);
__declspec(dllimport) int __cdecl _commit(int descriptor);
__declspec(dllimport) int __cdecl _open_osfhandle(intptr_t handle, int flags);
__declspec(dllimport) int __cdecl _waccess(const wchar_t *path, int mode);
__declspec(dllimport) int __cdecl _wunlink(const wchar_t *path);
#ifndef setmode
static inline int setmode(int fd, int mode) { return _setmode(fd, mode); }
#endif
#ifndef read
static inline int read(int fd, void *data, unsigned int size) { return _read(fd, data, size); }
#endif
#ifndef write
static inline int write(int fd, const void *data, unsigned int size) { return _write(fd, data, size); }
#endif
#ifndef close
static inline int close(int fd) { return _close(fd); }
#endif
#ifndef lseek
static inline long lseek(int fd, long off, int origin) { return _lseek(fd, off, origin); }
#endif
#ifndef unlink
static inline int unlink(const char *path) { return _unlink(path); }
#endif
#ifndef access
static inline int access(const char *path, int mode) { return _access(path, mode); }
#endif
#ifndef isatty
static inline int isatty(int fd) { return _isatty(fd); }
#endif

#ifdef __cplusplus
}
#endif
#endif
