// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_MACROS_DOS_PTHREAD_MACROS_H
#define LLVM_LIBC_MACROS_DOS_PTHREAD_MACROS_H

#include "../llvm-libc-types/__pthread_cleanup_buffer.h"
#include "time-macros.h"

#define PTHREAD_NULL 0
#define PTHREAD_CREATE_JOINABLE 0
#define PTHREAD_CREATE_DETACHED 1

#define PTHREAD_MUTEX_NORMAL 0
#define PTHREAD_MUTEX_ERRORCHECK 1
#define PTHREAD_MUTEX_RECURSIVE 2
#define PTHREAD_MUTEX_DEFAULT PTHREAD_MUTEX_NORMAL
#define PTHREAD_MUTEX_INITIALIZER { {0, 0}, 0, 0, PTHREAD_MUTEX_NORMAL }

#define PTHREAD_COND_INITIALIZER { {0}, CLOCK_REALTIME, PTHREAD_PROCESS_PRIVATE }
#define PTHREAD_RWLOCK_INITIALIZER { {0, 0}, {0}, 0, 0, 0, {0} }
#define PTHREAD_ONCE_INIT {0, {0, 0}}

#define PTHREAD_PROCESS_PRIVATE 0
#define PTHREAD_PROCESS_SHARED 1
#define PTHREAD_SCOPE_SYSTEM 0
#define PTHREAD_INHERIT_SCHED 0
#define PTHREAD_EXPLICIT_SCHED 1

#define PTHREAD_STACK_MIN 16384
#define PTHREAD_KEYS_MAX 128
#define PTHREAD_DESTRUCTOR_ITERATIONS 4

#define PTHREAD_CANCELED ((void *)-1)
#define PTHREAD_CANCEL_ENABLE 0
#define PTHREAD_CANCEL_DISABLE 1
#define PTHREAD_CANCEL_DEFERRED 0
#define PTHREAD_CANCEL_ASYNCHRONOUS 1
#define SIGVTALRM 26
#define SIG_BLOCK 0
#define SIG_UNBLOCK 1
#define SIG_SETMASK 2

#ifdef __cplusplus
extern "C" {
#endif
void __dos32_pthread_cleanup_push(__pthread_cleanup_buffer *buffer);
void __dos32_pthread_cleanup_pop(__pthread_cleanup_buffer *buffer,
                                 int execute);
#ifdef __cplusplus
}
#endif

#define pthread_cleanup_push(routine, argument)                               \
  {                                                                            \
    __pthread_cleanup_buffer __dos32_cleanup_scope;                            \
    __dos32_cleanup_scope.__routine = (routine);                               \
    __dos32_cleanup_scope.__argument = (argument);                             \
    __dos32_pthread_cleanup_push(&__dos32_cleanup_scope);
#define pthread_cleanup_pop(execute)                                            \
  __dos32_pthread_cleanup_pop(&__dos32_cleanup_scope, (execute));               \
  }

#endif // LLVM_LIBC_MACROS_DOS_PTHREAD_MACROS_H
