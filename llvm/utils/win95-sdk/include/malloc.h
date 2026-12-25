// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_MALLOC_H
#define __WIN95_SDK_MALLOC_H
#include <stdlib.h>
typedef struct _heapinfo {
  int *_pentry;
  size_t _size;
  int _useflag;
} _HEAPINFO;
#define _HEAPOK (-2)
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _heapwalk(_HEAPINFO *info);
#ifdef __cplusplus
}
#endif
#endif
