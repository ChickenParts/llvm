// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_TYPES_DOS_SIGSET_T_H
#define LLVM_LIBC_TYPES_DOS_SIGSET_T_H
typedef struct {
  unsigned long __signals[1];
} sigset_t;
#endif // LLVM_LIBC_TYPES_DOS_SIGSET_T_H
