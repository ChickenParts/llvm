//===-- stdarg.h - Varargs definitions for classic Mac 68K ------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_STDARG_H
#define LLVM_UTILS_MAC68K_INCLUDE_STDARG_H

typedef __builtin_va_list va_list;
#define va_start(ap, parameter) __builtin_va_start(ap, parameter)
#define va_arg(ap, type) __builtin_va_arg(ap, type)
#define va_end(ap) __builtin_va_end(ap)
#define va_copy(destination, source) __builtin_va_copy(destination, source)

#endif
