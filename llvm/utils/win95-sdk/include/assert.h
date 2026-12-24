// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_ASSERT_DECLARED
#define __WIN95_SDK_ASSERT_DECLARED
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) void __cdecl
_assert(const char *expression, const char *file, unsigned line);
#ifdef __cplusplus
}
#endif
#endif

// Re-evaluate NDEBUG each time this standard header is included.
#undef assert
#ifdef NDEBUG
#define assert(...) ((void)0)
#else
#define assert(...)                                                           \
  ((__VA_ARGS__) ? (void)0 : _assert(#__VA_ARGS__, __FILE__, __LINE__))
#endif
