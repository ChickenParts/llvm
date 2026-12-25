// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_FENV_H
#define __WIN95_SDK_FENV_H

// LLVM libc's x87-only environment ABI. MSVCRT40 predates C99 fenv.
typedef struct { unsigned char __x87[28]; } fenv_t;
typedef unsigned short fexcept_t;

#define FE_DIVBYZERO 0x1
#define FE_INEXACT 0x2
#define FE_INVALID 0x4
#define FE_OVERFLOW 0x8
#define FE_UNDERFLOW 0x10
#define FE_DENORM 0x20
#define FE_ALL_EXCEPT (FE_DIVBYZERO | FE_INEXACT | FE_INVALID | FE_OVERFLOW | FE_UNDERFLOW | FE_DENORM)
#define FE_TONEAREST 0
#define FE_DOWNWARD 0x400
#define FE_UPWARD 0x800
#define FE_TOWARDZERO 0xc00
#define FE_DFL_ENV ((fenv_t *)-1)

#ifdef __cplusplus
extern "C" {
#endif
int feclearexcept(int exceptions);
int fetestexcept(int exceptions);
int fegetround(void);
int fesetround(int rounding);
int fegetenv(fenv_t *environment);
int fesetenv(const fenv_t *environment);
int fegetexceptflag(fexcept_t *flag, int exceptions);
int fesetexceptflag(const fexcept_t *flag, int exceptions);
int feraiseexcept(int exceptions);
int feholdexcept(fenv_t *environment);
int feupdateenv(const fenv_t *environment);
#ifdef __cplusplus
}
#endif
#endif
