// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_DOS_UTIME_H
#define LLVM_LIBC_DOS_UTIME_H
#include <llvm-libc-types/time_t.h>
struct utimbuf { time_t actime; time_t modtime; };
#ifdef __cplusplus
extern "C" {
#endif
int utime(const char *, const struct utimbuf *);
#ifdef __cplusplus
}
#endif
#endif
