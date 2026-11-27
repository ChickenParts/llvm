// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "thread_runtime.h"

#include <stdlib.h>

enum {
  THREAD_SLOT_COUNT = 8,
  THREAD_SLOT_MASK = THREAD_SLOT_COUNT - 1,
  THREAD_SLOT_BITS = 3,
  THREAD_GENERATION_MASK = 0x1fffffff,
  THREAD_MIN_STACK_SIZE = 1024,
  THREAD_DEFAULT_STACK_SIZE = 16 * 1024
};

typedef struct {
  uint32_t stack_pointer;
} ThreadContext;

enum ThreadState {
  THREAD_FREE,
  THREAD_RUNNING,
  THREAD_RUNNABLE,
  THREAD_BLOCKED_JOIN,
  THREAD_BLOCKED_CONDITION,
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
  struct ThreadControl *joiner;
  void *wait_object;
} ThreadControl;

_Static_assert((THREAD_SLOT_COUNT & THREAD_SLOT_MASK) == 0,
               "thread slot count must be a power of two");
_Static_assert(sizeof(uintptr_t) == sizeof(uint32_t),
               "DOS32 thread contexts require 32-bit pointers");

static ThreadControl Threads[THREAD_SLOT_COUNT];
static ThreadControl *Current;
static unsigned LastSlot;
static int Initialized;

extern void dos32_context_switch(ThreadContext *from, ThreadContext *to);

static void initialize_runtime(void) {
  if (Initialized)
    return;
  Threads[0].id = 0;
  Threads[0].state = THREAD_RUNNING;
  Current = &Threads[0];
  LastSlot = 0;
  Initialized = 1;
}

static unsigned thread_slot(const ThreadControl *thread) {
  return (unsigned)(thread - Threads);
}

static ThreadControl *find_thread(dos32_thread_t id) {
  unsigned slot = id & THREAD_SLOT_MASK;
  if (!id || !slot)
    return 0;
  ThreadControl *thread = &Threads[slot];
  return thread->state != THREAD_FREE && thread->id == id ? thread : 0;
}

// Save the current task only at explicit runtime yield or wait points. This
// runtime does not switch tasks from a timer or interrupt handler.
static int schedule(void) {
  ThreadControl *previous = Current;
  if (previous->state == THREAD_RUNNING)
    previous->state = THREAD_RUNNABLE;

  for (unsigned distance = 1; distance < THREAD_SLOT_COUNT; ++distance) {
    unsigned slot = (LastSlot + distance) & THREAD_SLOT_MASK;
    ThreadControl *next = &Threads[slot];
    if (next->state != THREAD_RUNNABLE)
      continue;

    next->state = THREAD_RUNNING;
    Current = next;
    LastSlot = slot;
    dos32_context_switch(&previous->context, &next->context);
    return 1;
  }

  if (previous->state == THREAD_RUNNABLE)
    previous->state = THREAD_RUNNING;
  return 0;
}

static void thread_finished(void *result) __attribute__((noreturn));
static void thread_finished(void *result) {
  ThreadControl *finished = Current;
  finished->result = result;
  finished->state = THREAD_FINISHED;
  if (finished->joiner &&
      finished->joiner->state == THREAD_BLOCKED_JOIN)
    finished->joiner->state = THREAD_RUNNABLE;

  schedule();
  __builtin_trap();
}

static void thread_start(ThreadControl *thread) __attribute__((noreturn));
static void thread_start(ThreadControl *thread) {
  thread_finished(thread->function(thread->argument));
}

static void initialize_context(ThreadControl *thread) {
  // Leave room for the argument word and keep the i386 SysV entry stack
  // alignment: (ESP + 4) is 16-byte aligned on function entry.
  uintptr_t top = (uintptr_t)thread->stack + thread->stack_size -
                  sizeof(uint32_t);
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

int dos32_thread_create(dos32_thread_t *id, dos32_thread_fn function,
                        void *argument, size_t stack_size) {
  if (!id || !function)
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

  if (!stack_size)
    stack_size = THREAD_DEFAULT_STACK_SIZE;
  if (stack_size < THREAD_MIN_STACK_SIZE)
    return DOS32_THREAD_INVALID;

  void *stack = malloc(stack_size);
  if (!stack)
    return DOS32_THREAD_NO_MEMORY;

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
  thread->joiner = 0;
  thread->wait_object = 0;
  initialize_context(thread);
  *id = thread->id;
  return DOS32_THREAD_OK;
}

int dos32_thread_join(dos32_thread_t id, void **result) {
  initialize_runtime();
  ThreadControl *thread = find_thread(id);
  if (!thread)
    return DOS32_THREAD_INVALID;
  if (thread == Current || thread->joiner)
    return DOS32_THREAD_DEADLOCK;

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
  }

  if (result)
    *result = thread->result;
  free(thread->stack);
  thread->stack = 0;
  thread->stack_size = 0;
  thread->id = 0;
  thread->state = THREAD_FREE;
  thread->function = 0;
  thread->argument = 0;
  thread->result = 0;
  thread->specific = 0;
  thread->joiner = 0;
  thread->wait_object = 0;
  thread->context.stack_pointer = 0;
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

int dos32_condition_init(dos32_condition_t *condition) {
  if (!condition)
    return DOS32_THREAD_INVALID;
  condition->waiters = 0;
  return DOS32_THREAD_OK;
}

int dos32_condition_wait(dos32_condition_t *condition,
                         dos32_mutex_t *mutex) {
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

static int wake_condition(dos32_condition_t *condition, int all) {
  if (!condition)
    return DOS32_THREAD_INVALID;
  initialize_runtime();
  for (unsigned slot = 0; slot < THREAD_SLOT_COUNT; ++slot) {
    ThreadControl *thread = &Threads[slot];
    if (thread->state != THREAD_BLOCKED_CONDITION ||
        thread->wait_object != condition)
      continue;
    thread->state = THREAD_RUNNABLE;
    thread->wait_object = 0;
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
