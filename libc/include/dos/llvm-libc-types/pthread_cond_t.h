// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_TYPES_PTHREAD_COND_T_H
#define LLVM_LIBC_TYPES_PTHREAD_COND_T_H
#include <dos32/thread_runtime.h>
#include "clockid_t.h"
typedef struct {
  dos32_condition_t __condition;
  clockid_t __clock;
  int __pshared;
} pthread_cond_t;
#endif // LLVM_LIBC_TYPES_PTHREAD_COND_T_H
