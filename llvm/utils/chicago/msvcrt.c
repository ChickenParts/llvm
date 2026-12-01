//===-- msvcrt.c - Bind the Chicago bootstrap to legacy MSVCRT ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <errno.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static_assert(sizeof(FILE) == 32, "Expected the legacy MSVCRT FILE layout");
static_assert(offsetof(FILE, _file) == 16,
              "Expected the legacy FILE fd offset");

static FILE *__cdecl legacy_stream(unsigned index) {
  return index < 3 ? __iob_func() + index : NULL;
}

static void *__cdecl bootstrap_aligned_malloc(size_t size, size_t alignment) {
  if (alignment == 0 || (alignment & (alignment - 1)) != 0) {
    errno = EINVAL;
    return NULL;
  }
  if (alignment < alignof(void *))
    alignment = alignof(void *);

  size_t overhead = sizeof(void *) + (alignment - 1);
  if (size > SIZE_MAX - overhead) {
    errno = ENOMEM;
    return NULL;
  }
  void *base = malloc(size + overhead);
  if (base == NULL)
    return NULL;

  uintptr_t start = (uintptr_t)((char *)base + sizeof(void *));
  uintptr_t address = (start + alignment - 1) & ~(uintptr_t)(alignment - 1);
  void **aligned = (void **)address;
  aligned[-1] = base;
  return aligned;
}

static void __cdecl bootstrap_aligned_free(void *ptr) {
  if (ptr != NULL)
    free(((void **)ptr)[-1]);
}

// Modern MinGW headers declare these three functions dllimport. Satisfy the
// generated IAT references locally. The i386 C symbol prefix supplies the
// first underscore of each COFF __imp_ name.
FILE *(__cdecl *const _imp____acrt_iob_func)(unsigned) = legacy_stream;
void *(__cdecl *const _imp___aligned_malloc)(size_t,
                                             size_t) = bootstrap_aligned_malloc;
void(__cdecl *const _imp___aligned_free)(void *) = bootstrap_aligned_free;
