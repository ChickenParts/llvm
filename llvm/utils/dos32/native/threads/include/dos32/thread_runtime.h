// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_UTILS_DOS32_NATIVE_THREADS_THREAD_RUNTIME_H
#define LLVM_UTILS_DOS32_NATIVE_THREADS_THREAD_RUNTIME_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef uint32_t dos32_thread_t;
typedef uint32_t dos32_tls_key_t;
typedef void *(*dos32_thread_fn)(void *);
typedef void (*dos32_tls_destructor_fn)(void *);

enum dos32_thread_status {
  DOS32_THREAD_OK = 0,
  DOS32_THREAD_INVALID,
  DOS32_THREAD_NO_MEMORY,
  DOS32_THREAD_NO_SLOT,
  DOS32_THREAD_DEADLOCK,
  DOS32_THREAD_PERMISSION,
  DOS32_THREAD_BUSY,
  DOS32_THREAD_TIMEOUT,
  DOS32_THREAD_NO_KEY,
  DOS32_THREAD_TIME_ERROR
};

typedef struct dos32_mutex {
  uint32_t locked;
  dos32_thread_t owner;
} dos32_mutex_t;

typedef struct dos32_condition {
  uint32_t waiters;
} dos32_condition_t;

typedef struct dos32_recursive_mutex {
  dos32_mutex_t mutex;
  dos32_thread_t owner;
  uint32_t depth;
} dos32_recursive_mutex_t;

typedef struct dos32_once {
  uint32_t state;
} dos32_once_t;

// A zero stack size selects the 16 KB default. Hosted DOS tools may override
// this through __dos32_thread_stack_size. The initial thread is created
// implicitly and has a nonzero id. All created threads must be joined or
// detached.
int dos32_thread_create(dos32_thread_t *thread, dos32_thread_fn function,
                        void *argument, size_t stack_size);
int dos32_thread_join(dos32_thread_t thread, void **result);
int dos32_thread_detach(dos32_thread_t thread);
void dos32_thread_yield(void);
dos32_thread_t dos32_thread_self(void);

// This single pointer is scheduler state, not compiler or C++ TLS. It is
// cleared when a joined thread's control block is reused.
void *dos32_thread_get_specific(void);
int dos32_thread_set_specific(void *value);

int dos32_mutex_init(dos32_mutex_t *mutex);
int dos32_mutex_lock(dos32_mutex_t *mutex);
int dos32_mutex_trylock(dos32_mutex_t *mutex);
int dos32_mutex_unlock(dos32_mutex_t *mutex);
int dos32_mutex_destroy(dos32_mutex_t *mutex);
int dos32_recursive_mutex_init(dos32_recursive_mutex_t *mutex);
int dos32_recursive_mutex_lock(dos32_recursive_mutex_t *mutex);
int dos32_recursive_mutex_trylock(dos32_recursive_mutex_t *mutex);
int dos32_recursive_mutex_unlock(dos32_recursive_mutex_t *mutex);
int dos32_recursive_mutex_destroy(dos32_recursive_mutex_t *mutex);
int dos32_condition_init(dos32_condition_t *condition);
int dos32_condition_wait(dos32_condition_t *condition,
                         dos32_mutex_t *mutex);
int dos32_condition_timedwait(dos32_condition_t *condition,
                              dos32_mutex_t *mutex,
                              uint64_t absolute_time_ns);
int dos32_condition_signal(dos32_condition_t *condition);
int dos32_condition_broadcast(dos32_condition_t *condition);
int dos32_condition_destroy(dos32_condition_t *condition);

int dos32_tls_create(dos32_tls_key_t *key,
                     dos32_tls_destructor_fn destructor);
void *dos32_tls_get(dos32_tls_key_t key);
int dos32_tls_set(dos32_tls_key_t key, void *value);
int dos32_thread_sleep_for(uint64_t nanoseconds);

#ifdef __cplusplus
} // extern "C"
#endif

#endif // LLVM_UTILS_DOS32_NATIVE_THREADS_THREAD_RUNTIME_H
