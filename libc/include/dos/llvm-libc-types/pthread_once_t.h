// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_TYPES_PTHREAD_ONCE_T_H
#define LLVM_LIBC_TYPES_PTHREAD_ONCE_T_H
#include <dos32/thread_runtime.h>
typedef struct {
  __UINT32_TYPE__ __state;
  dos32_mutex_t __lock;
} pthread_once_t;
#endif // LLVM_LIBC_TYPES_PTHREAD_ONCE_T_H
