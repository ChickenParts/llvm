//===-- string.h - Memory/string declarations for classic Mac 68K -*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_STRING_H
#define LLVM_UTILS_MAC68K_INCLUDE_STRING_H

#include <stddef.h>

#if defined(__cplusplus)
#define __MAC68K_RESTRICT __restrict
extern "C" {
#else
#define __MAC68K_RESTRICT restrict
#endif

void *memcpy(void *__MAC68K_RESTRICT destination,
             const void *__MAC68K_RESTRICT source, size_t count);
void *memmove(void *destination, const void *source, size_t count);
void *memset(void *destination, int value, size_t count);
int memcmp(const void *left, const void *right, size_t count);
size_t strlen(const char *string);

#if defined(__cplusplus)
}
#endif

#undef __MAC68K_RESTRICT

#endif
