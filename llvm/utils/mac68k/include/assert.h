//===-- assert.h - Assertions for classic Mac 68K ----------------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#undef assert

#ifdef NDEBUG
#define assert(expression) ((void)0)
#else
#if defined(__cplusplus)
extern "C" {
[[noreturn]] void __mac68k_assert_fail(const char *expression,
                                       const char *file, unsigned int line,
                                       const char *function);
}
#else
_Noreturn void __mac68k_assert_fail(const char *expression,
                                    const char *file, unsigned int line,
                                    const char *function);
#endif
#define assert(expression)                                                  \
  ((expression)                                                             \
       ? (void)0                                                            \
       : __mac68k_assert_fail(#expression, __FILE__, __LINE__, __func__))
#endif
