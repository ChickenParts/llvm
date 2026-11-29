// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_TYPES_PTHREAD_MUTEX_T_H
#define LLVM_LIBC_TYPES_PTHREAD_MUTEX_T_H
#include <dos32/thread_runtime.h>
#include "pthread_t.h"
typedef struct {
  dos32_mutex_t __lock;
  pthread_t __owner;
  __UINT32_TYPE__ __recursion;
  int __type;
} pthread_mutex_t;
#endif // LLVM_LIBC_TYPES_PTHREAD_MUTEX_T_H
