//===-- stdlib.h - Freestanding process declarations for Mac 68K -*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_STDLIB_H
#define LLVM_UTILS_MAC68K_INCLUDE_STDLIB_H

#include <stddef.h>

#if defined(__cplusplus)
#define __MAC68K_NORETURN [[noreturn]]
extern "C" {
#else
#define __MAC68K_NORETURN _Noreturn
#endif

#define EXIT_SUCCESS 0
#define EXIT_FAILURE 1

int atexit(void (*function)(void));
__MAC68K_NORETURN void exit(int status);
__MAC68K_NORETURN void _Exit(int status);
__MAC68K_NORETURN void abort(void);

#if defined(__cplusplus)
}
#endif

#undef __MAC68K_NORETURN

#endif
