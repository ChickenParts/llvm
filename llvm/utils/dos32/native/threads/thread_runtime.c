// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <dos32/thread_runtime.h>

#include <errno.h>
#include <stdlib.h>
#include <time.h>

enum {
  THREAD_SLOT_COUNT = 8,
  THREAD_SLOT_MASK = THREAD_SLOT_COUNT - 1,
  THREAD_SLOT_BITS = 3,
  THREAD_MAIN_ID = 1,
  THREAD_TLS_KEY_COUNT = 128,
  THREAD_TLS_KEY_MASK = THREAD_TLS_KEY_COUNT - 1,
  THREAD_TLS_KEY_BITS = 7,
  THREAD_TLS_GENERATION_MASK = 0x01ffffff,
  THREAD_TLS_DESTRUCTOR_ITERATIONS = 4,
  THREAD_GENERATION_MASK = 0x1fffffff,
  THREAD_MIN_STACK_SIZE = 1024,
  THREAD_DEFAULT_STACK_SIZE = 16 * 1024
};

extern const unsigned char __dos32_thread_stack_size[] __attribute__((weak));
extern unsigned char __llvm_libc_heap_limit[], __dos32_stack_top[];

typedef struct {
  uint32_t stack_pointer;
} ThreadContext;

enum ThreadState {
  THREAD_FREE,
  THREAD_RUNNING,
  THREAD_RUNNABLE,
  THREAD_BLOCKED_JOIN,
  THREAD_BLOCKED_CONDITION,
  THREAD_BLOCKED_TIMED_CONDITION,
  THREAD_FINISHED
};

typedef struct ThreadControl {
  ThreadContext context;
  void *stack;
  size_t stack_size;
  dos32_thread_t id;
  uint32_t generation;
  enum ThreadState state;
  dos32_thread_fn function;
  void *argument;
  void *result;
  void *specific;
  void *tls_values[THREAD_TLS_KEY_COUNT];
  struct ThreadControl *joiner;
  void *wait_object;
  uint64_t wakeup_time_ns;
  int timed_out;
  int timed_error;
  clockid_t wakeup_clock_id;
  int detached;
  int owns_stack;
  int cancel_pending;
  int cancel_enabled;
  int cancel_type;
  int task_errno;
  uint32_t pending_signals;
} ThreadControl;

typedef struct {
  dos32_tls_destructor_fn destructor;
  uint32_t generation;
  int allocated;
} ThreadTlsKey;

_Static_assert((THREAD_SLOT_COUNT & THREAD_SLOT_MASK) == 0,
               "thread slot count must be a power of two");
_Static_assert(sizeof(uintptr_t) == sizeof(uint32_t),
               "DOS32 thread contexts require 32-bit pointers");

static ThreadControl Threads[THREAD_SLOT_COUNT];
static ThreadControl *Current;
static unsigned LastSlot;
static int Initialized;
static ThreadTlsKey TlsKeys[THREAD_TLS_KEY_COUNT];
static int TlsExitRegistered;

static void cleanup_exit_tls(void);

extern void dos32_context_switch(ThreadContext *from, ThreadContext *to);

static void initialize_runtime(void) {
  if (Initialized)
    return;
  Threads[0].id = THREAD_MAIN_ID;
  Threads[0].state = THREAD_RUNNING;
  Threads[0].cancel_enabled = 1;
  Threads[0].cancel_type = 0;
  Current = &Threads[0];
  LastSlot = 0;
  Initialized = 1;
}

static int read_time_ns(clockid_t clock_id, uint64_t *result) {
  struct timespec now;
  int base = clock_id == CLOCK_REALTIME    ? TIME_UTC
             : clock_id == CLOCK_MONOTONIC ? TIME_MONOTONIC
                                           : 0;
  if (!base || timespec_get(&now, base) != base || now.tv_sec < 0 ||
      now.tv_nsec < 0 || now.tv_nsec >= 1000000000L)
    return 0;
  if ((uint64_t)now.tv_sec > UINT64_MAX / 1000000000ULL)
    *result = UINT64_MAX;
  else
    *result = (uint64_t)now.tv_sec * 1000000000ULL + (uint64_t)now.tv_nsec;
  return 1;
}

static void release_thread_slot(ThreadControl *thread) {
  if (thread->owns_stack)
    free(thread->stack);
  thread->stack = 0;
  thread->stack_size = 0;
  thread->id = 0;
  thread->state = THREAD_FREE;
  thread->function = 0;
  thread->argument = 0;
  thread->result = 0;
  thread->specific = 0;
  for (unsigned i = 0; i < THREAD_TLS_KEY_COUNT; ++i)
    thread->tls_values[i] = 0;
  thread->joiner = 0;
  thread->wait_object = 0;
  thread->wakeup_time_ns = 0;
  thread->timed_out = 0;
  thread->timed_error = 0;
  thread->wakeup_clock_id = CLOCK_REALTIME;
  thread->detached = 0;
  thread->owns_stack = 0;
  thread->cancel_pending = 0;
  thread->cancel_enabled = 1;
  thread->cancel_type = 0;
  thread->task_errno = 0;
  thread->pending_signals = 0;
  thread->context.stack_pointer = 0;
}

static void reap_detached_threads(void) {
  for (unsigned slot = 1; slot < THREAD_SLOT_COUNT; ++slot) {
    ThreadControl *thread = &Threads[slot];
    if (thread != Current && thread->state == THREAD_FINISHED &&
        thread->detached && !thread->joiner)
      release_thread_slot(thread);
  }
}

static int has_timed_waiters(void) {
  for (unsigned slot = 0; slot < THREAD_SLOT_COUNT; ++slot)
    if (Threads[slot].state == THREAD_BLOCKED_TIMED_CONDITION)
      return 1;
  return 0;
}

static int has_live_tasks(void) {
  for (unsigned slot = 0; slot < THREAD_SLOT_COUNT; ++slot)
    if (Threads[slot].state != THREAD_FREE &&
        Threads[slot].state != THREAD_FINISHED)
      return 1;
  return 0;
}

static void wake_expired_timed_waiters(void) {
  for (unsigned slot = 0; slot < THREAD_SLOT_COUNT; ++slot) {
    ThreadControl *thread = &Threads[slot];
    uint64_t now;
    if (thread->state != THREAD_BLOCKED_TIMED_CONDITION)
      continue;
    if (!read_time_ns(thread->wakeup_clock_id, &now)) {
      dos32_condition_t *condition = thread->wait_object;
      thread->state = THREAD_RUNNABLE;
      thread->wait_object = 0;
      thread->timed_error = 1;
      if (condition && condition->waiters)
        --condition->waiters;
      continue;
    }
    if (thread->wakeup_time_ns > now)
      continue;
    dos32_condition_t *condition = thread->wait_object;
    thread->state = THREAD_RUNNABLE;
    thread->wait_object = 0;
    thread->timed_out = 1;
    if (condition && condition->waiters)
      --condition->waiters;
  }
}

static unsigned thread_slot(const ThreadControl *thread) {
  return (unsigned)(thread - Threads);
}

static ThreadControl *find_thread(dos32_thread_t id) {
  if (!id)
    return 0;
  if (id == THREAD_MAIN_ID)
    return Threads[0].state == THREAD_FREE ? 0 : &Threads[0];
  unsigned slot = id & THREAD_SLOT_MASK;
  if (!slot)
    return 0;
  ThreadControl *thread = &Threads[slot];
  return thread->state != THREAD_FREE && thread->id == id ? thread : 0;
}

static unsigned tls_slot(dos32_tls_key_t key) {
  unsigned slot = key & THREAD_TLS_KEY_MASK;
  uint32_t generation = key >> THREAD_TLS_KEY_BITS;
  if (!generation || !TlsKeys[slot].allocated ||
      TlsKeys[slot].generation != generation)
    return THREAD_TLS_KEY_COUNT;
  return slot;
}

static void cleanup_thread_tls(ThreadControl *thread) {
  for (unsigned iteration = 0; iteration < THREAD_TLS_DESTRUCTOR_ITERATIONS;
       ++iteration) {
    int called_destructor = 0;
    for (unsigned slot = 0; slot < THREAD_TLS_KEY_COUNT; ++slot) {
      void *value = thread->tls_values[slot];
      dos32_tls_destructor_fn destructor = TlsKeys[slot].destructor;
      thread->tls_values[slot] = 0;
      if (!value || !TlsKeys[slot].allocated || !destructor)
        continue;
      called_destructor = 1;
      destructor(value);
    }
    if (!called_destructor)
      break;
  }
  for (unsigned slot = 0; slot < THREAD_TLS_KEY_COUNT; ++slot)
    thread->tls_values[slot] = 0;
}

static void cleanup_exit_tls(void) {
  if (TlsExitRegistered && Current)
    cleanup_thread_tls(Current);
}

// libc calls this before global C++ destructors so the exiting task's TLS
// teardown does not depend on atexit registration order.
void __dos32_cleanup_exit_tls(void) { cleanup_exit_tls(); }

// Save the current task only at explicit runtime yield or wait points. This
// runtime does not switch tasks from a timer or interrupt handler.
static int schedule(void) {
  ThreadControl *previous = Current;
  if (previous->state == THREAD_RUNNING)
    previous->state = THREAD_RUNNABLE;

  for (;;) {
    reap_detached_threads();
    wake_expired_timed_waiters();
    for (unsigned distance = 1; distance < THREAD_SLOT_COUNT; ++distance) {
      unsigned slot = (LastSlot + distance) & THREAD_SLOT_MASK;
      ThreadControl *next = &Threads[slot];
      if (next->state != THREAD_RUNNABLE)
        continue;

      next->state = THREAD_RUNNING;
      Current = next;
      LastSlot = slot;
      dos32_context_switch(&previous->context, &next->context);
      reap_detached_threads();
      return 1;
    }

    if (has_timed_waiters())
      continue;
    break;
  }

  if (previous->state == THREAD_RUNNABLE)
    previous->state = THREAD_RUNNING;
  return 0;
}

static void thread_finished(void *result) __attribute__((noreturn));
static void thread_finished(void *result) {
  ThreadControl *finished = Current;
  cleanup_thread_tls(finished);
  finished->result = result;
  finished->state = THREAD_FINISHED;
  if (finished->joiner && finished->joiner->state == THREAD_BLOCKED_JOIN)
    finished->joiner->state = THREAD_RUNNABLE;

  schedule();
  if (has_live_tasks())
    __builtin_trap();
  exit(0);
}

static void thread_start(ThreadControl *thread) __attribute__((noreturn));
static void thread_start(ThreadControl *thread) {
  thread_finished(thread->function(thread->argument));
}

static void initialize_context(ThreadControl *thread) {
  // Leave room for the argument word and keep the i386 SysV entry stack
  // alignment: (ESP + 4) is 16-byte aligned on function entry.
  uintptr_t top =
      (uintptr_t)thread->stack + thread->stack_size - sizeof(uint32_t);
  top &= ~(uintptr_t)15;
  uint32_t *entry_stack = (uint32_t *)(top - sizeof(uint32_t));
  entry_stack[0] = 0;
  entry_stack[1] = (uint32_t)(uintptr_t)thread;

  uint32_t *saved_frame = entry_stack - 5;
  saved_frame[0] = 0; // EDI
  saved_frame[1] = 0; // ESI
  saved_frame[2] = 0; // EBX
  saved_frame[3] = 0; // EBP
  saved_frame[4] = (uint32_t)(uintptr_t)thread_start;
  thread->context.stack_pointer = (uint32_t)(uintptr_t)saved_frame;
}

static int create_thread(dos32_thread_t *id, dos32_thread_fn function,
                         void *argument, void *stack, size_t stack_size,
                         int owns_stack) {
  if (!id || !function || !stack || stack_size < THREAD_MIN_STACK_SIZE ||
      (uintptr_t)stack > UINTPTR_MAX - stack_size)
    return DOS32_THREAD_INVALID;
  initialize_runtime();

  ThreadControl *thread = 0;
  for (unsigned slot = 1; slot < THREAD_SLOT_COUNT; ++slot) {
    if (Threads[slot].state == THREAD_FREE) {
      thread = &Threads[slot];
      break;
    }
  }
  if (!thread)
    return DOS32_THREAD_NO_SLOT;

  uint32_t generation = (thread->generation + 1) & THREAD_GENERATION_MASK;
  if (!generation)
    generation = 1;
  thread->generation = generation;
  thread->id = (generation << THREAD_SLOT_BITS) | thread_slot(thread);
  thread->state = THREAD_RUNNABLE;
  thread->stack = stack;
  thread->stack_size = stack_size;
  thread->function = function;
  thread->argument = argument;
  thread->result = 0;
  thread->specific = 0;
  for (unsigned i = 0; i < THREAD_TLS_KEY_COUNT; ++i)
    thread->tls_values[i] = 0;
  thread->joiner = 0;
  thread->wait_object = 0;
  thread->wakeup_time_ns = 0;
  thread->timed_out = 0;
  thread->timed_error = 0;
  thread->wakeup_clock_id = CLOCK_REALTIME;
  thread->detached = 0;
  thread->owns_stack = owns_stack;
  thread->cancel_pending = 0;
  thread->cancel_enabled = 1;
  thread->cancel_type = 0;
  thread->task_errno = 0;
  thread->pending_signals = 0;
  initialize_context(thread);
  *id = thread->id;
  return DOS32_THREAD_OK;
}

size_t dos32_thread_default_stack_size(void) {
  size_t configured = (uintptr_t)__dos32_thread_stack_size;
  return configured ? configured : THREAD_DEFAULT_STACK_SIZE;
}

int dos32_thread_create(dos32_thread_t *id, dos32_thread_fn function,
                        void *argument, size_t stack_size) {
  if (!id || !function)
    return DOS32_THREAD_INVALID;
  if (!stack_size)
    stack_size = dos32_thread_default_stack_size();
  if (stack_size < THREAD_MIN_STACK_SIZE)
    return DOS32_THREAD_INVALID;
  void *stack = malloc(stack_size);
  if (!stack)
    return DOS32_THREAD_NO_MEMORY;
  int status = create_thread(id, function, argument, stack, stack_size, 1);
  if (status != DOS32_THREAD_OK)
    free(stack);
  return status;
}

int dos32_thread_create_with_stack(dos32_thread_t *id, dos32_thread_fn function,
                                   void *argument, void *stack,
                                   size_t stack_size) {
  return create_thread(id, function, argument, stack, stack_size, 0);
}

int dos32_thread_join(dos32_thread_t id, void **result) {
  initialize_runtime();
  ThreadControl *thread = find_thread(id);
  if (!thread)
    return DOS32_THREAD_INVALID;
  if (thread == Current)
    return DOS32_THREAD_DEADLOCK;
  if (thread->detached)
    return DOS32_THREAD_DETACHED;
  if (thread->joiner)
    return DOS32_THREAD_ALREADY_JOINED;

  thread->joiner = Current;
  while (thread->state != THREAD_FINISHED) {
    Current->wait_object = thread;
    Current->state = THREAD_BLOCKED_JOIN;
    if (!schedule()) {
      Current->state = THREAD_RUNNING;
      Current->wait_object = 0;
      thread->joiner = 0;
      return DOS32_THREAD_DEADLOCK;
    }
    if (Current->cancel_pending && Current->cancel_enabled) {
      if (thread->joiner == Current)
        thread->joiner = 0;
      Current->wait_object = 0;
      return DOS32_THREAD_CANCELED;
    }
  }

  if (result)
    *result = thread->result;
  release_thread_slot(thread);
  return DOS32_THREAD_OK;
}

int dos32_thread_detach(dos32_thread_t id) {
  initialize_runtime();
  ThreadControl *thread = find_thread(id);
  if (!thread)
    return DOS32_THREAD_INVALID;
  if (thread->joiner)
    return DOS32_THREAD_ALREADY_JOINED;
  if (thread->detached)
    return DOS32_THREAD_DETACHED;
  thread->detached = 1;
  reap_detached_threads();
  return DOS32_THREAD_OK;
}

void dos32_thread_exit(void *result) { thread_finished(result); }

static void wake_canceled_waiter(ThreadControl *thread) {
  if (thread->state == THREAD_BLOCKED_CONDITION ||
      thread->state == THREAD_BLOCKED_TIMED_CONDITION) {
    dos32_condition_t *condition = thread->wait_object;
    if (condition && condition->waiters)
      --condition->waiters;
    thread->wait_object = 0;
    thread->state = THREAD_RUNNABLE;
  } else if (thread->state == THREAD_BLOCKED_JOIN) {
    ThreadControl *target = thread->wait_object;
    if (target && target->joiner == thread)
      target->joiner = 0;
    thread->wait_object = 0;
    thread->state = THREAD_RUNNABLE;
  }
}

int dos32_thread_cancel(dos32_thread_t id) {
  initialize_runtime();
  ThreadControl *thread = find_thread(id);
  if (!thread)
    return DOS32_THREAD_INVALID;
  thread->cancel_pending = 1;
  if (thread->cancel_enabled)
    wake_canceled_waiter(thread);
  return DOS32_THREAD_OK;
}

int dos32_thread_cancel_pending(void) {
  initialize_runtime();
  return Current->cancel_pending && Current->cancel_enabled;
}

int dos32_thread_set_cancel_enabled(int enabled, int *previous) {
  initialize_runtime();
  if (enabled != 0 && enabled != 1)
    return DOS32_THREAD_INVALID;
  if (previous)
    *previous = Current->cancel_enabled;
  Current->cancel_enabled = enabled;
  return DOS32_THREAD_OK;
}

int dos32_thread_set_cancel_type(int type, int *previous) {
  initialize_runtime();
  if (type != 0)
    return DOS32_THREAD_UNSUPPORTED;
  if (previous)
    *previous = Current->cancel_type;
  Current->cancel_type = type;
  return DOS32_THREAD_OK;
}

int dos32_thread_queue_signal(dos32_thread_t id, int signal_number) {
  initialize_runtime();
  ThreadControl *thread = find_thread(id);
  if (!thread)
    return DOS32_THREAD_INVALID;
  if (signal_number < 1 || signal_number > 31)
    return DOS32_THREAD_INVALID;
  thread->pending_signals |= (uint32_t)1 << signal_number;
  return DOS32_THREAD_OK;
}

int dos32_thread_take_signal(int *signal_number) {
  initialize_runtime();
  if (!signal_number)
    return DOS32_THREAD_INVALID;
  uint32_t pending = Current->pending_signals;
  if (!pending)
    return DOS32_THREAD_BUSY;
  int number = 1;
  while (!(pending & ((uint32_t)1 << number)))
    ++number;
  Current->pending_signals &= ~((uint32_t)1 << number);
  *signal_number = number;
  return DOS32_THREAD_OK;
}

void dos32_thread_yield(void) {
  initialize_runtime();
  schedule();
}

dos32_thread_t dos32_thread_self(void) {
  initialize_runtime();
  return Current->id;
}

int dos32_thread_slot(dos32_thread_t id) {
  initialize_runtime();
  ThreadControl *thread = find_thread(id);
  return thread ? (int)thread_slot(thread) : -1;
}

int dos32_thread_exists(dos32_thread_t id) {
  initialize_runtime();
  return find_thread(id) != 0;
}

int dos32_thread_get_stack(dos32_thread_t id, void **base, size_t *size,
                           int *detached) {
  if (!base || !size || !detached)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  ThreadControl *thread = find_thread(id);
  if (!thread)
    return DOS32_THREAD_INVALID;
  if (thread == &Threads[0]) {
    uintptr_t bottom = (uintptr_t)__llvm_libc_heap_limit;
    uintptr_t top = (uintptr_t)__dos32_stack_top;
    if (top <= bottom)
      return DOS32_THREAD_UNSUPPORTED;
    *base = (void *)bottom;
    *size = top - bottom;
  } else {
    *base = thread->stack;
    *size = thread->stack_size;
  }
  *detached = thread->detached;
  return DOS32_THREAD_OK;
}

int *dos32_thread_errno_location(void) {
  initialize_runtime();
  return &Current->task_errno;
}

int *__dos32_pthread_errno_ptr(void) { return dos32_thread_errno_location(); }

void *dos32_thread_get_specific(void) {
  initialize_runtime();
  return Current->specific;
}

int dos32_thread_set_specific(void *value) {
  initialize_runtime();
  Current->specific = value;
  return DOS32_THREAD_OK;
}

int dos32_mutex_init(dos32_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  mutex->locked = 0;
  mutex->owner = 0;
  return DOS32_THREAD_OK;
}

int dos32_mutex_lock(dos32_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  while (mutex->locked) {
    if (mutex->owner == Current->id)
      return DOS32_THREAD_DEADLOCK;
    if (!schedule())
      return DOS32_THREAD_DEADLOCK;
  }
  mutex->locked = 1;
  mutex->owner = Current->id;
  return DOS32_THREAD_OK;
}

int dos32_mutex_trylock(dos32_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (mutex->locked)
    return mutex->owner == Current->id ? DOS32_THREAD_DEADLOCK
                                       : DOS32_THREAD_BUSY;
  return dos32_mutex_lock(mutex);
}

int dos32_mutex_unlock(dos32_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (!mutex->locked || mutex->owner != Current->id)
    return DOS32_THREAD_PERMISSION;
  mutex->locked = 0;
  mutex->owner = 0;
  return DOS32_THREAD_OK;
}

int dos32_mutex_destroy(dos32_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  return mutex->locked ? DOS32_THREAD_BUSY : DOS32_THREAD_OK;
}

int dos32_recursive_mutex_init(dos32_recursive_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  mutex->mutex.locked = 0;
  mutex->mutex.owner = 0;
  mutex->owner = 0;
  mutex->depth = 0;
  return DOS32_THREAD_OK;
}

int dos32_recursive_mutex_lock(dos32_recursive_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (mutex->depth && mutex->owner == Current->id) {
    if (mutex->depth == UINT32_MAX)
      return DOS32_THREAD_BUSY;
    ++mutex->depth;
    return DOS32_THREAD_OK;
  }
  int status = dos32_mutex_lock(&mutex->mutex);
  if (status != DOS32_THREAD_OK)
    return status;
  mutex->owner = Current->id;
  mutex->depth = 1;
  return DOS32_THREAD_OK;
}

int dos32_recursive_mutex_trylock(dos32_recursive_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (mutex->depth && mutex->owner == Current->id) {
    if (mutex->depth == UINT32_MAX)
      return DOS32_THREAD_BUSY;
    ++mutex->depth;
    return DOS32_THREAD_OK;
  }
  int status = dos32_mutex_trylock(&mutex->mutex);
  if (status != DOS32_THREAD_OK)
    return status;
  mutex->owner = Current->id;
  mutex->depth = 1;
  return DOS32_THREAD_OK;
}

int dos32_recursive_mutex_unlock(dos32_recursive_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (!mutex->depth || mutex->owner != Current->id)
    return DOS32_THREAD_PERMISSION;
  if (--mutex->depth)
    return DOS32_THREAD_OK;
  mutex->owner = 0;
  return dos32_mutex_unlock(&mutex->mutex);
}

int dos32_recursive_mutex_destroy(dos32_recursive_mutex_t *mutex) {
  if (!mutex)
    return DOS32_THREAD_INVALID;
  return mutex->depth ? DOS32_THREAD_BUSY : dos32_mutex_destroy(&mutex->mutex);
}

int dos32_condition_init(dos32_condition_t *condition) {
  if (!condition)
    return DOS32_THREAD_INVALID;
  condition->waiters = 0;
  return DOS32_THREAD_OK;
}

int dos32_condition_wait(dos32_condition_t *condition, dos32_mutex_t *mutex) {
  if (!condition || !mutex)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (!mutex->locked || mutex->owner != Current->id)
    return DOS32_THREAD_PERMISSION;

  ThreadControl *waiter = Current;
  ++condition->waiters;
  int status = dos32_mutex_unlock(mutex);
  if (status != DOS32_THREAD_OK) {
    --condition->waiters;
    return status;
  }
  waiter->wait_object = condition;
  waiter->state = THREAD_BLOCKED_CONDITION;
  if (!schedule()) {
    waiter->state = THREAD_RUNNING;
    waiter->wait_object = 0;
    --condition->waiters;
    dos32_mutex_lock(mutex);
    return DOS32_THREAD_DEADLOCK;
  }

  waiter->wait_object = 0;
  return dos32_mutex_lock(mutex);
}

int dos32_condition_timedwait(dos32_condition_t *condition,
                              dos32_mutex_t *mutex, uint64_t absolute_time_ns) {
  return dos32_condition_clock_timedwait(condition, mutex, CLOCK_REALTIME,
                                         absolute_time_ns);
}

int dos32_condition_clock_timedwait(dos32_condition_t *condition,
                                    dos32_mutex_t *mutex, int clock_id,
                                    uint64_t absolute_time_ns) {
  if (!condition || !mutex ||
      (clock_id != CLOCK_REALTIME && clock_id != CLOCK_MONOTONIC))
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (!mutex->locked || mutex->owner != Current->id)
    return DOS32_THREAD_PERMISSION;

  uint64_t now;
  if (!read_time_ns((clockid_t)clock_id, &now))
    return DOS32_THREAD_TIME_ERROR;
  if (absolute_time_ns <= now)
    return DOS32_THREAD_TIMEOUT;

  ThreadControl *waiter = Current;
  ++condition->waiters;
  int status = dos32_mutex_unlock(mutex);
  if (status != DOS32_THREAD_OK) {
    --condition->waiters;
    return status;
  }
  waiter->wait_object = condition;
  waiter->wakeup_time_ns = absolute_time_ns;
  waiter->wakeup_clock_id = (clockid_t)clock_id;
  waiter->timed_out = 0;
  waiter->timed_error = 0;
  waiter->state = THREAD_BLOCKED_TIMED_CONDITION;
  schedule();

  waiter->wait_object = 0;
  waiter->wakeup_time_ns = 0;
  status = dos32_mutex_lock(mutex);
  if (status != DOS32_THREAD_OK)
    return status;
  if (waiter->timed_error)
    return DOS32_THREAD_TIME_ERROR;
  return waiter->timed_out ? DOS32_THREAD_TIMEOUT : DOS32_THREAD_OK;
}

static int wake_condition(dos32_condition_t *condition, int all) {
  if (!condition)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  for (unsigned slot = 0; slot < THREAD_SLOT_COUNT; ++slot) {
    ThreadControl *thread = &Threads[slot];
    if (thread->state != THREAD_BLOCKED_CONDITION ||
        thread->wait_object != condition) {
      if (thread->state != THREAD_BLOCKED_TIMED_CONDITION ||
          thread->wait_object != condition)
        continue;
    }
    thread->state = THREAD_RUNNABLE;
    thread->wait_object = 0;
    thread->timed_out = 0;
    thread->timed_error = 0;
    if (condition->waiters)
      --condition->waiters;
    if (!all)
      break;
  }
  return DOS32_THREAD_OK;
}

int dos32_condition_signal(dos32_condition_t *condition) {
  return wake_condition(condition, 0);
}

int dos32_condition_broadcast(dos32_condition_t *condition) {
  return wake_condition(condition, 1);
}

int dos32_condition_destroy(dos32_condition_t *condition) {
  if (!condition)
    return DOS32_THREAD_INVALID;
  return condition->waiters ? DOS32_THREAD_BUSY : DOS32_THREAD_OK;
}

int dos32_tls_create(dos32_tls_key_t *key, dos32_tls_destructor_fn destructor) {
  if (!key)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  if (!TlsExitRegistered) {
    if (atexit(cleanup_exit_tls) != 0)
      return DOS32_THREAD_NO_KEY;
    TlsExitRegistered = 1;
  }
  for (unsigned slot = 0; slot < THREAD_TLS_KEY_COUNT; ++slot) {
    ThreadTlsKey *candidate = &TlsKeys[slot];
    if (candidate->allocated)
      continue;
    uint32_t generation =
        (candidate->generation + 1) & THREAD_TLS_GENERATION_MASK;
    if (!generation)
      generation = 1;
    candidate->generation = generation;
    candidate->destructor = destructor;
    candidate->allocated = 1;
    *key = (generation << THREAD_TLS_KEY_BITS) | slot;
    return DOS32_THREAD_OK;
  }
  return DOS32_THREAD_NO_KEY;
}

int dos32_tls_delete(dos32_tls_key_t key) {
  initialize_runtime();
  unsigned slot = tls_slot(key);
  if (slot == THREAD_TLS_KEY_COUNT)
    return DOS32_THREAD_NO_KEY;
  TlsKeys[slot].allocated = 0;
  TlsKeys[slot].destructor = 0;
  for (unsigned thread = 0; thread < THREAD_SLOT_COUNT; ++thread)
    Threads[thread].tls_values[slot] = 0;
  return DOS32_THREAD_OK;
}

void *dos32_tls_get(dos32_tls_key_t key) {
  initialize_runtime();
  unsigned slot = tls_slot(key);
  return slot == THREAD_TLS_KEY_COUNT ? 0 : Current->tls_values[slot];
}

int dos32_tls_set(dos32_tls_key_t key, void *value) {
  initialize_runtime();
  unsigned slot = tls_slot(key);
  if (slot == THREAD_TLS_KEY_COUNT)
    return DOS32_THREAD_NO_KEY;
  Current->tls_values[slot] = value;
  return DOS32_THREAD_OK;
}

int dos32_thread_sleep_for(uint64_t nanoseconds) {
  if (!nanoseconds)
    return DOS32_THREAD_OK;
  uint64_t now;
  if (!read_time_ns(CLOCK_MONOTONIC, &now))
    return DOS32_THREAD_TIME_ERROR;
  uint64_t deadline =
      nanoseconds > UINT64_MAX - now ? UINT64_MAX : now + nanoseconds;
  do {
    dos32_thread_yield();
    if (!read_time_ns(CLOCK_MONOTONIC, &now))
      return DOS32_THREAD_TIME_ERROR;
  } while (now < deadline);
  return DOS32_THREAD_OK;
}
