// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_TYPES_PTHREAD_RWLOCK_T_H
#define LLVM_LIBC_TYPES_PTHREAD_RWLOCK_T_H
#include <dos32/thread_runtime.h>
#include "pthread_t.h"
typedef struct {
  dos32_mutex_t __lock;
  dos32_condition_t __condition;
  __UINT32_TYPE__ __readers;
  __UINT32_TYPE__ __waiting_writers;
  pthread_t __writer;
  __UINT32_TYPE__ __reader_count[DOS32_THREAD_SLOT_COUNT];
} pthread_rwlock_t;
#endif // LLVM_LIBC_TYPES_PTHREAD_RWLOCK_T_H
