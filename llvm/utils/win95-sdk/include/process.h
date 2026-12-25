// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_PROCESS_H
#define __WIN95_SDK_PROCESS_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) uintptr_t __cdecl
_beginthreadex(void *security, unsigned stack_size,
               unsigned(__stdcall *start)(void *), void *argument,
               unsigned flags, unsigned *thread_id);
__declspec(dllimport) void __cdecl _endthreadex(unsigned code);
__declspec(dllimport) int __cdecl _getpid(void);
#ifdef __cplusplus
}
#endif
#endif
