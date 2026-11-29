// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_UTILS_DOS32_NATIVE_THREADS_THREAD_RUNTIME_H
#define LLVM_UTILS_DOS32_NATIVE_THREADS_THREAD_RUNTIME_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define DOS32_THREAD_SLOT_COUNT 8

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
  DOS32_THREAD_TIME_ERROR,
  DOS32_THREAD_CANCELED,
  DOS32_THREAD_INTERRUPTED,
  DOS32_THREAD_UNSUPPORTED,
  DOS32_THREAD_DETACHED,
  DOS32_THREAD_ALREADY_JOINED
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
// detached. A supplied stack remains owned by the caller.
int dos32_thread_create(dos32_thread_t *thread, dos32_thread_fn function,
                        void *argument, size_t stack_size);
int dos32_thread_create_with_stack(dos32_thread_t *thread,
                                   dos32_thread_fn function, void *argument,
                                   void *stack, size_t stack_size);
int dos32_thread_join(dos32_thread_t thread, void **result);
int dos32_thread_detach(dos32_thread_t thread);
void dos32_thread_exit(void *result) __attribute__((noreturn));
void dos32_thread_yield(void);
dos32_thread_t dos32_thread_self(void);
int dos32_thread_slot(dos32_thread_t thread);
int dos32_thread_exists(dos32_thread_t thread);
// Return the stack size selected for a worker created with size zero.
size_t dos32_thread_default_stack_size(void);
// Query the live task's actual stack allocation and detach state.
int dos32_thread_get_stack(dos32_thread_t thread, void **base, size_t *size,
                           int *detached);
int *dos32_thread_errno_location(void);

// Cooperative deferred cancellation. Asynchronous cancellation is unsupported.
int dos32_thread_cancel(dos32_thread_t thread);
int dos32_thread_cancel_pending(void);
int dos32_thread_set_cancel_enabled(int enabled, int *previous);
int dos32_thread_set_cancel_type(int type, int *previous);

// Signals are coalesced by number and dispatched by the target task at its next
// scheduler-aware blocking point. A zero signal only checks task existence.
int dos32_thread_queue_signal(dos32_thread_t thread, int signal_number);
int dos32_thread_take_signal(int *signal_number);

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
int dos32_condition_wait(dos32_condition_t *condition, dos32_mutex_t *mutex);
int dos32_condition_timedwait(dos32_condition_t *condition,
                              dos32_mutex_t *mutex, uint64_t absolute_time_ns);
int dos32_condition_clock_timedwait(dos32_condition_t *condition,
                                    dos32_mutex_t *mutex, int clock_id,
                                    uint64_t absolute_time_ns);
int dos32_condition_signal(dos32_condition_t *condition);
int dos32_condition_broadcast(dos32_condition_t *condition);
int dos32_condition_destroy(dos32_condition_t *condition);

int dos32_tls_create(dos32_tls_key_t *key, dos32_tls_destructor_fn destructor);
int dos32_tls_delete(dos32_tls_key_t key);
void *dos32_tls_get(dos32_tls_key_t key);
int dos32_tls_set(dos32_tls_key_t key, void *value);
int dos32_thread_sleep_for(uint64_t nanoseconds);

#ifdef __cplusplus
} // extern "C"
#endif

#endif // LLVM_UTILS_DOS32_NATIVE_THREADS_THREAD_RUNTIME_H
