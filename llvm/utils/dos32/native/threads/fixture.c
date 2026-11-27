// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <dos32/thread_runtime.h>

#include <assert.h>
#include <stdint.h>
#include <stdio.h>

enum { WORKER_COUNT = 3, ITERATIONS = 64, REPEATED_CREATES = 32 };

typedef struct {
  unsigned id;
} WorkerArgument;

static dos32_mutex_t gate;
static dos32_condition_t ready_condition;
static dos32_condition_t start_condition;
static dos32_condition_t finished_condition;
static WorkerArgument worker_arguments[WORKER_COUNT];
static WorkerArgument repeated_arguments[REPEATED_CREATES];
static unsigned worker_specific[WORKER_COUNT];
static unsigned repeated_specific[REPEATED_CREATES];
static uintptr_t stack_addresses[WORKER_COUNT];
static unsigned ready_count;
static unsigned finished_count;
static unsigned start_workers;
static unsigned protected_count;
static dos32_tls_key_t tls_key;
static unsigned tls_destructor_calls;
static unsigned tls_destructor_errors;

static void tls_destructor(void *value) {
  if (value)
    ++tls_destructor_calls;
  else
    ++tls_destructor_errors;
}

extern int dos32_thread_api_probe(void);

static void *worker(void *argument) {
  WorkerArgument *worker_argument = argument;
  int stack_marker = (int)worker_argument->id;
  const unsigned id = worker_argument->id;

  if (dos32_thread_get_specific() != 0 ||
      dos32_thread_set_specific(&worker_specific[id]) != DOS32_THREAD_OK ||
      dos32_thread_get_specific() != &worker_specific[id] ||
      dos32_tls_set(tls_key, &worker_specific[id]) != DOS32_THREAD_OK ||
      dos32_tls_get(tls_key) != &worker_specific[id])
    return (void *)(uintptr_t)1;
  stack_addresses[id] = (uintptr_t)&stack_marker;

  if (dos32_mutex_lock(&gate) != DOS32_THREAD_OK)
    return (void *)(uintptr_t)2;
  ++ready_count;
  dos32_condition_signal(&ready_condition);
  while (!start_workers) {
    if (dos32_condition_wait(&start_condition, &gate) != DOS32_THREAD_OK) {
      dos32_mutex_unlock(&gate);
      return (void *)(uintptr_t)3;
    }
  }

  for (unsigned i = 0; i < ITERATIONS; ++i) {
    ++protected_count;
    // Yielding inside the critical section makes the other workers contend
    // for this lock and exercises saved registers across a context switch.
    if (i == 0)
      dos32_thread_yield();
  }
  ++finished_count;
  dos32_condition_signal(&finished_condition);
  dos32_mutex_unlock(&gate);
  return (void *)(uintptr_t)(id + 101);
}

static void *repeated_worker(void *argument) {
  WorkerArgument *worker_argument = argument;
  unsigned id = worker_argument->id;
  if (dos32_thread_get_specific() != 0 ||
      dos32_thread_set_specific(&repeated_specific[id]) != DOS32_THREAD_OK ||
      dos32_thread_get_specific() != &repeated_specific[id])
    return (void *)(uintptr_t)1;
  return argument;
}

int main(void) {
  dos32_thread_t workers[WORKER_COUNT];
  void *result;
  static unsigned main_specific;

  assert(dos32_thread_api_probe() == DOS32_THREAD_OK);
  assert(dos32_thread_self() != 0);
  assert(dos32_thread_set_specific(&main_specific) == DOS32_THREAD_OK);
  assert(dos32_tls_create(&tls_key, tls_destructor) == DOS32_THREAD_OK);
  assert(dos32_mutex_init(&gate) == DOS32_THREAD_OK);
  assert(dos32_condition_init(&ready_condition) == DOS32_THREAD_OK);
  assert(dos32_condition_init(&start_condition) == DOS32_THREAD_OK);
  assert(dos32_condition_init(&finished_condition) == DOS32_THREAD_OK);
  assert(dos32_mutex_unlock(&gate) == DOS32_THREAD_PERMISSION);
  assert(dos32_mutex_lock(&gate) == DOS32_THREAD_OK);
  assert(dos32_mutex_lock(&gate) == DOS32_THREAD_DEADLOCK);
  assert(dos32_mutex_unlock(&gate) == DOS32_THREAD_OK);

  for (unsigned i = 0; i < WORKER_COUNT; ++i) {
    worker_arguments[i].id = i;
    assert(dos32_thread_create(&workers[i], worker, &worker_arguments[i], 0) ==
           DOS32_THREAD_OK);
  }

  assert(dos32_mutex_lock(&gate) == DOS32_THREAD_OK);
  while (ready_count != WORKER_COUNT)
    assert(dos32_condition_wait(&ready_condition, &gate) == DOS32_THREAD_OK);
  start_workers = 1;
  assert(dos32_condition_broadcast(&start_condition) == DOS32_THREAD_OK);
  assert(dos32_mutex_unlock(&gate) == DOS32_THREAD_OK);

  assert(dos32_mutex_lock(&gate) == DOS32_THREAD_OK);
  while (finished_count != WORKER_COUNT)
    assert(dos32_condition_wait(&finished_condition, &gate) ==
           DOS32_THREAD_OK);
  assert(dos32_mutex_unlock(&gate) == DOS32_THREAD_OK);

  assert(protected_count == WORKER_COUNT * ITERATIONS);
  assert(stack_addresses[0] != stack_addresses[1]);
  assert(stack_addresses[0] != stack_addresses[2]);
  assert(stack_addresses[1] != stack_addresses[2]);
  for (unsigned i = 0; i < WORKER_COUNT; ++i) {
    dos32_thread_t stale = workers[i];
    assert(dos32_thread_join(workers[i], &result) == DOS32_THREAD_OK);
    assert((uintptr_t)result == i + 101);
    assert(dos32_thread_join(stale, 0) == DOS32_THREAD_INVALID);
  }
  assert(tls_destructor_calls == WORKER_COUNT);
  assert(tls_destructor_errors == 0);
  assert(dos32_thread_get_specific() == &main_specific);

  for (unsigned i = 0; i < REPEATED_CREATES; ++i) {
    dos32_thread_t thread;
    repeated_arguments[i].id = i;
    assert(dos32_thread_create(&thread, repeated_worker,
                               &repeated_arguments[i], 0) == DOS32_THREAD_OK);
    assert(dos32_thread_join(thread, &result) == DOS32_THREAD_OK);
    assert(result == &repeated_arguments[i]);
  }

  assert(dos32_thread_get_specific() == &main_specific);
  puts("DOS32 THREADS PASS");
  return 37;
}
