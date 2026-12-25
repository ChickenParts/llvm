// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_SETJMP_H
#define __WIN95_SDK_SETJMP_H
// MSVCRT40 stores the i386 general registers and SEH state in 16 DWORDs.
typedef unsigned long jmp_buf[16];
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl _setjmp(jmp_buf environment)
    __attribute__((returns_twice));
__declspec(dllimport) void __cdecl longjmp(jmp_buf environment, int value)
    __attribute__((noreturn));
#ifdef __cplusplus
}
#endif
#define setjmp _setjmp
#endif
