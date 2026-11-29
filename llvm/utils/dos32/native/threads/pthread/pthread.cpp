// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <pthread.h>
#include <signal.h>

#include <dos32/thread_runtime.h>
#include <errno.h>
#include <stdint.h>
#include <time.h>
extern "C" {
int sigprocmask(int, const sigset_t *, sigset_t *) __attribute__((weak));
void __llvm_libc_dos_signal_clone_thread_state(int, int) __attribute__((weak));
}

namespace {

struct StartData {
  __pthread_start_t function;
  void *argument;
};

static StartData Starts[DOS32_THREAD_SLOT_COUNT];
static __pthread_cleanup_buffer *CleanupTops[DOS32_THREAD_SLOT_COUNT];
static uint32_t SignalMasks[DOS32_THREAD_SLOT_COUNT];

int status_to_errno(int status) {
  switch (status) {
  case DOS32_THREAD_OK:
    return 0;
  case DOS32_THREAD_INVALID:
    return EINVAL;
  case DOS32_THREAD_NO_MEMORY:
    return ENOMEM;
  case DOS32_THREAD_NO_SLOT:
  case DOS32_THREAD_NO_KEY:
    return EAGAIN;
  case DOS32_THREAD_DEADLOCK:
    return EDEADLK;
  case DOS32_THREAD_PERMISSION:
    return EPERM;
  case DOS32_THREAD_BUSY:
    return EBUSY;
  case DOS32_THREAD_TIMEOUT:
    return ETIMEDOUT;
  case DOS32_THREAD_TIME_ERROR:
    return EINVAL;
  case DOS32_THREAD_CANCELED:
    return EINTR;
  case DOS32_THREAD_INTERRUPTED:
    return EINTR;
  case DOS32_THREAD_UNSUPPORTED:
    return ENOTSUP;
  case DOS32_THREAD_DETACHED:
  case DOS32_THREAD_ALREADY_JOINED:
    return EINVAL;
  }
  return EINVAL;
}

int thread_status_to_errno(int status) {
  if (status == DOS32_THREAD_INVALID)
    return ESRCH;
  return status_to_errno(status);
}

int current_slot() {
  int slot = dos32_thread_slot(dos32_thread_self());
  return slot >= 0 && slot < DOS32_THREAD_SLOT_COUNT ? slot : -1;
}

void *thread_start(void *opaque) {
  int slot = current_slot();
  if (slot < 0)
    return PTHREAD_CANCELED;
  StartData start = Starts[slot];
  pthread_testcancel();
  void *result = start.function(start.argument);
  CleanupTops[slot] = nullptr;
  return result;
}

void run_cleanup_handlers() {
  int slot = current_slot();
  if (slot < 0)
    return;
  while (CleanupTops[slot]) {
    __pthread_cleanup_buffer *buffer = CleanupTops[slot];
    CleanupTops[slot] = buffer->__previous;
    buffer->__previous = nullptr;
    if (buffer->__routine)
      buffer->__routine(buffer->__argument);
  }
}

uint32_t signal_bit(int signal_number) {
  return (uint32_t)1 << (signal_number - 1);
}

uint32_t get_signal_set(const sigset_t *set) {
  return static_cast<uint32_t>(set->__signals[0]);
}

void set_signal_set(sigset_t *set, uint32_t bits) {
  set->__signals[0] = static_cast<unsigned long>(bits);
}

uint32_t supported_thread_signal_mask() {
  uint32_t mask = signal_bit(SIGABRT) | signal_bit(SIGFPE) |
                  signal_bit(SIGILL) | signal_bit(SIGINT) |
                  signal_bit(SIGSEGV) | signal_bit(SIGTERM);
#ifdef SIGVTALRM
  mask |= signal_bit(SIGVTALRM);
#endif
  return mask;
}
struct OnceCleanup {
  pthread_once_t *once;
};

void reset_once(void *opaque) {
  OnceCleanup *cleanup = static_cast<OnceCleanup *>(opaque);
  cleanup->once->__state = 0;
  (void)dos32_mutex_unlock(&cleanup->once->__lock);
}

} // namespace

extern "C" {

int __dos32_pthread_current_signal_slot(void) { return current_slot(); }

void __dos32_pthread_cleanup_push(__pthread_cleanup_buffer *buffer) {
  int slot = current_slot();
  if (!buffer || slot < 0)
    return;
  buffer->__previous = CleanupTops[slot];
  CleanupTops[slot] = buffer;
}

void __dos32_pthread_cleanup_pop(__pthread_cleanup_buffer *buffer,
                                 int execute) {
  int slot = current_slot();
  if (!buffer || slot < 0)
    return;
  __pthread_cleanup_buffer **link = &CleanupTops[slot];
  while (*link && *link != buffer)
    link = &(*link)->__previous;
  if (*link == buffer)
    *link = buffer->__previous;
  buffer->__previous = nullptr;
  if (execute && buffer->__routine)
    buffer->__routine(buffer->__argument);
}

int pthread_attr_init(pthread_attr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  attribute->__detachstate = PTHREAD_CREATE_JOINABLE;
  attribute->__inheritsched = PTHREAD_INHERIT_SCHED;
  attribute->__schedpolicy = 0;
  attribute->__schedparam.sched_priority = 0;
  attribute->__stack = nullptr;
  attribute->__stacksize = 0;
  attribute->__guardsize = 0;
  return 0;
}

int pthread_attr_destroy(pthread_attr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  attribute->__stack = nullptr;
  attribute->__stacksize = 0;
  attribute->__detachstate = PTHREAD_CREATE_JOINABLE;
  return 0;
}

int pthread_attr_getstack(const pthread_attr_t *attribute, void **stack,
                          size_t *stack_size) noexcept {
  if (!attribute || !stack || !stack_size)
    return EINVAL;
  *stack = attribute->__stack;
  *stack_size = attribute->__stacksize ? attribute->__stacksize
                                       : dos32_thread_default_stack_size();
  return 0;
}

int pthread_attr_getguardsize(const pthread_attr_t *attribute,
                              size_t *guard_size) noexcept {
  if (!attribute || !guard_size)
    return EINVAL;
  *guard_size = attribute->__guardsize;
  return 0;
}

int pthread_getattr_np(pthread_t thread, pthread_attr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  void *stack;
  size_t stack_size;
  int detached;
  int status = dos32_thread_get_stack(thread, &stack, &stack_size, &detached);
  if (status)
    return thread_status_to_errno(status);
  int result = pthread_attr_init(attribute);
  if (result)
    return result;
  attribute->__stack = stack;
  attribute->__stacksize = stack_size;
  attribute->__detachstate =
      detached ? PTHREAD_CREATE_DETACHED : PTHREAD_CREATE_JOINABLE;
  return 0;
}

int pthread_attr_setdetachstate(pthread_attr_t *attribute,
                                int detach_state) noexcept {
  if (!attribute || (detach_state != PTHREAD_CREATE_JOINABLE &&
                     detach_state != PTHREAD_CREATE_DETACHED))
    return EINVAL;
  attribute->__detachstate = detach_state;
  return 0;
}

int pthread_attr_setstacksize(pthread_attr_t *attribute,
                              size_t stack_size) noexcept {
  if (!attribute || stack_size < PTHREAD_STACK_MIN)
    return EINVAL;
  attribute->__stacksize = stack_size;
  return 0;
}

int pthread_attr_setstack(pthread_attr_t *attribute, void *stack,
                          size_t stack_size) noexcept {
  if (!attribute || !stack || stack_size < PTHREAD_STACK_MIN ||
      reinterpret_cast<uintptr_t>(stack) > UINTPTR_MAX - stack_size)
    return EINVAL;
  attribute->__stack = stack;
  attribute->__stacksize = stack_size;
  return 0;
}

int pthread_mutexattr_init(pthread_mutexattr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  *attribute = PTHREAD_MUTEX_DEFAULT;
  return 0;
}

int pthread_mutexattr_destroy(pthread_mutexattr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  *attribute = PTHREAD_MUTEX_DEFAULT;
  return 0;
}

int pthread_mutexattr_settype(pthread_mutexattr_t *attribute,
                              int type) noexcept {
  if (!attribute ||
      (type != PTHREAD_MUTEX_NORMAL && type != PTHREAD_MUTEX_ERRORCHECK &&
       type != PTHREAD_MUTEX_RECURSIVE))
    return EINVAL;
  *attribute = static_cast<unsigned int>(type);
  return 0;
}

int pthread_mutexattr_gettype(const pthread_mutexattr_t *attribute,
                              int *type) noexcept {
  if (!attribute || !type || *attribute > PTHREAD_MUTEX_RECURSIVE)
    return EINVAL;
  *type = static_cast<int>(*attribute);
  return 0;
}

int pthread_mutexattr_setpshared(pthread_mutexattr_t *attribute,
                                 int pshared) noexcept {
  if (!attribute ||
      (pshared != PTHREAD_PROCESS_PRIVATE && pshared != PTHREAD_PROCESS_SHARED))
    return EINVAL;
  return pshared == PTHREAD_PROCESS_PRIVATE ? 0 : ENOTSUP;
}

int pthread_mutex_init(pthread_mutex_t *mutex,
                       const pthread_mutexattr_t *attribute) noexcept {
  if (!mutex)
    return EINVAL;
  unsigned int type = attribute ? *attribute : PTHREAD_MUTEX_DEFAULT;
  if (type > PTHREAD_MUTEX_RECURSIVE)
    return EINVAL;
  int status = dos32_mutex_init(&mutex->__lock);
  if (status)
    return status_to_errno(status);
  mutex->__owner = PTHREAD_NULL;
  mutex->__recursion = 0;
  mutex->__type = static_cast<int>(type);
  return 0;
}

int pthread_mutex_destroy(pthread_mutex_t *mutex) noexcept {
  if (!mutex)
    return EINVAL;
  int status = dos32_mutex_destroy(&mutex->__lock);
  if (status)
    return status_to_errno(status);
  mutex->__owner = PTHREAD_NULL;
  mutex->__recursion = 0;
  mutex->__type = PTHREAD_MUTEX_DEFAULT;
  return 0;
}

int pthread_mutex_lock(pthread_mutex_t *mutex) noexcept {
  if (!mutex || mutex->__type < PTHREAD_MUTEX_NORMAL ||
      mutex->__type > PTHREAD_MUTEX_RECURSIVE)
    return EINVAL;
  pthread_t self = pthread_self();
  if (mutex->__type == PTHREAD_MUTEX_RECURSIVE && mutex->__owner == self &&
      mutex->__recursion) {
    if (mutex->__recursion == UINT32_MAX)
      return EAGAIN;
    ++mutex->__recursion;
    return 0;
  }
  int status = dos32_mutex_lock(&mutex->__lock);
  if (status)
    return status_to_errno(status);
  mutex->__owner = self;
  mutex->__recursion = 1;
  return 0;
}

int pthread_mutex_trylock(pthread_mutex_t *mutex) noexcept {
  if (!mutex || mutex->__type < PTHREAD_MUTEX_NORMAL ||
      mutex->__type > PTHREAD_MUTEX_RECURSIVE)
    return EINVAL;
  pthread_t self = pthread_self();
  if (mutex->__lock.locked) {
    if (mutex->__type == PTHREAD_MUTEX_RECURSIVE && mutex->__owner == self) {
      if (mutex->__recursion == UINT32_MAX)
        return EAGAIN;
      ++mutex->__recursion;
      return 0;
    }
    return EBUSY;
  }
  int status = dos32_mutex_trylock(&mutex->__lock);
  if (status)
    return status == DOS32_THREAD_BUSY ? EBUSY : status_to_errno(status);
  mutex->__owner = self;
  mutex->__recursion = 1;
  return 0;
}

int pthread_mutex_unlock(pthread_mutex_t *mutex) noexcept {
  if (!mutex || mutex->__owner != pthread_self() || !mutex->__recursion)
    return EPERM;
  if (mutex->__type == PTHREAD_MUTEX_RECURSIVE && --mutex->__recursion)
    return 0;
  mutex->__recursion = 0;
  mutex->__owner = PTHREAD_NULL;
  return status_to_errno(dos32_mutex_unlock(&mutex->__lock));
}

int pthread_condattr_init(pthread_condattr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  attribute->clock = CLOCK_REALTIME;
  attribute->pshared = PTHREAD_PROCESS_PRIVATE;
  return 0;
}

int pthread_condattr_destroy(pthread_condattr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  attribute->clock = CLOCK_REALTIME;
  attribute->pshared = PTHREAD_PROCESS_PRIVATE;
  return 0;
}

int pthread_condattr_setclock(pthread_condattr_t *attribute,
                              clockid_t clock) noexcept {
  if (!attribute || (clock != CLOCK_REALTIME && clock != CLOCK_MONOTONIC))
    return EINVAL;
  attribute->clock = clock;
  return 0;
}

int pthread_rwlockattr_init(pthread_rwlockattr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  attribute->pshared = PTHREAD_PROCESS_PRIVATE;
  attribute->pref = 0;
  return 0;
}

int pthread_rwlockattr_destroy(pthread_rwlockattr_t *attribute) noexcept {
  if (!attribute)
    return EINVAL;
  attribute->pshared = PTHREAD_PROCESS_PRIVATE;
  attribute->pref = 0;
  return 0;
}

int pthread_rwlockattr_setpshared(pthread_rwlockattr_t *attribute,
                                  int pshared) noexcept {
  if (!attribute ||
      (pshared != PTHREAD_PROCESS_PRIVATE && pshared != PTHREAD_PROCESS_SHARED))
    return EINVAL;
  if (pshared == PTHREAD_PROCESS_SHARED)
    return ENOTSUP;
  attribute->pshared = pshared;
  return 0;
}

int pthread_rwlockattr_getpshared(const pthread_rwlockattr_t *attribute,
                                  int *pshared) noexcept {
  if (!attribute || !pshared)
    return EINVAL;
  *pshared = attribute->pshared;
  return 0;
}

int pthread_condattr_setpshared(pthread_condattr_t *attribute,
                                int pshared) noexcept {
  if (!attribute ||
      (pshared != PTHREAD_PROCESS_PRIVATE && pshared != PTHREAD_PROCESS_SHARED))
    return EINVAL;
  if (pshared == PTHREAD_PROCESS_SHARED)
    return ENOTSUP;
  attribute->pshared = pshared;
  return 0;
}

int pthread_cond_init(pthread_cond_t *condition,
                      const pthread_condattr_t *attribute) noexcept {
  if (!condition)
    return EINVAL;
  clockid_t clock = attribute ? attribute->clock : CLOCK_REALTIME;
  int pshared = attribute ? attribute->pshared : PTHREAD_PROCESS_PRIVATE;
  if ((clock != CLOCK_REALTIME && clock != CLOCK_MONOTONIC) ||
      (pshared != PTHREAD_PROCESS_PRIVATE && pshared != PTHREAD_PROCESS_SHARED))
    return EINVAL;
  if (pshared == PTHREAD_PROCESS_SHARED)
    return ENOTSUP;
  int status = dos32_condition_init(&condition->__condition);
  if (status)
    return status_to_errno(status);
  condition->__clock = clock;
  condition->__pshared = pshared;
  return 0;
}

int pthread_cond_destroy(pthread_cond_t *condition) noexcept {
  if (!condition)
    return EINVAL;
  return status_to_errno(dos32_condition_destroy(&condition->__condition));
}

int pthread_cond_signal(pthread_cond_t *condition) noexcept {
  if (!condition)
    return EINVAL;
  return status_to_errno(dos32_condition_signal(&condition->__condition));
}

int pthread_cond_broadcast(pthread_cond_t *condition) noexcept {
  if (!condition)
    return EINVAL;
  return status_to_errno(dos32_condition_broadcast(&condition->__condition));
}

int pthread_cond_wait(pthread_cond_t *condition,
                      pthread_mutex_t *mutex) noexcept {
  if (!condition || !mutex)
    return EINVAL;
  if (mutex->__owner != pthread_self() || mutex->__recursion != 1)
    return EPERM;
  int status = dos32_condition_wait(&condition->__condition, &mutex->__lock);
  if (status)
    return status_to_errno(status);
  mutex->__owner = pthread_self();
  mutex->__recursion = 1;
  pthread_testcancel();
  return 0;
}

int pthread_cond_timedwait(pthread_cond_t *condition, pthread_mutex_t *mutex,
                           const struct timespec *deadline) noexcept {
  if (!condition || !mutex || !deadline || mutex->__owner != pthread_self() ||
      mutex->__recursion != 1)
    return EINVAL;
  if (deadline->tv_sec < 0 || deadline->tv_nsec < 0 ||
      deadline->tv_nsec >= 1000000000L)
    return EINVAL;
  uint64_t seconds = static_cast<uint64_t>(deadline->tv_sec);
  if (seconds > UINT64_MAX / 1000000000ULL)
    return EINVAL;
  uint64_t absolute = seconds * 1000000000ULL;
  uint64_t nanoseconds = static_cast<uint64_t>(deadline->tv_nsec);
  if (nanoseconds > UINT64_MAX - absolute)
    return EINVAL;
  absolute += nanoseconds;
  int status = dos32_condition_clock_timedwait(
      &condition->__condition, &mutex->__lock, condition->__clock, absolute);
  mutex->__owner = pthread_self();
  mutex->__recursion = 1;
  pthread_testcancel();
  return status_to_errno(status);
}

int pthread_create(pthread_t *thread, const pthread_attr_t *attribute,
                   __pthread_start_t function, void *argument) noexcept {
  if (!thread || !function)
    return EINVAL;
  int detach_state = PTHREAD_CREATE_JOINABLE;
  size_t stack_size = 0;
  void *stack = nullptr;
  if (attribute) {
    detach_state = attribute->__detachstate;
    stack_size = attribute->__stacksize;
    stack = attribute->__stack;
    if (detach_state != PTHREAD_CREATE_JOINABLE &&
        detach_state != PTHREAD_CREATE_DETACHED)
      return EINVAL;
    if (stack && stack_size < PTHREAD_STACK_MIN)
      return EINVAL;
    if (stack_size && stack_size < PTHREAD_STACK_MIN)
      return EINVAL;
    if (stack && reinterpret_cast<uintptr_t>(stack) > UINTPTR_MAX - stack_size)
      return EINVAL;
  }

  int status =
      stack ? dos32_thread_create_with_stack(thread, thread_start, nullptr,
                                             stack, stack_size)
            : dos32_thread_create(thread, thread_start, nullptr, stack_size);
  if (status)
    return status_to_errno(status);
  int slot = dos32_thread_slot(*thread);
  if (slot < 0 || slot >= DOS32_THREAD_SLOT_COUNT)
    return EAGAIN;
  int creator_slot = current_slot();
  Starts[slot].function = function;
  Starts[slot].argument = argument;
  CleanupTops[slot] = nullptr;
  SignalMasks[slot] = creator_slot >= 0 ? SignalMasks[creator_slot] : 0;
  if (__llvm_libc_dos_signal_clone_thread_state)
    __llvm_libc_dos_signal_clone_thread_state(creator_slot, slot);
  if (detach_state == PTHREAD_CREATE_DETACHED) {
    status = dos32_thread_detach(*thread);
    if (status)
      return status_to_errno(status);
  }
  return 0;
}

int pthread_join(pthread_t thread, void **result) noexcept {
  pthread_testcancel();
  int status = dos32_thread_join(thread, result);
  if (status == DOS32_THREAD_CANCELED)
    pthread_testcancel();
  return thread_status_to_errno(status);
}

int pthread_detach(pthread_t thread) noexcept {
  return thread_status_to_errno(dos32_thread_detach(thread));
}

int pthread_equal(pthread_t left, pthread_t right) noexcept {
  return left == right;
}

pthread_t pthread_self(void) noexcept { return dos32_thread_self(); }

[[noreturn]] void pthread_exit(void *result) noexcept {
  run_cleanup_handlers();
  int slot = current_slot();
  if (slot >= 0) {
    CleanupTops[slot] = nullptr;
    SignalMasks[slot] = 0;
  }
  dos32_thread_exit(result);
}

int pthread_key_create(pthread_key_t *key,
                       __pthread_tss_dtor_t destructor) noexcept {
  if (!key)
    return EINVAL;
  dos32_tls_key_t runtime_key;
  int status = dos32_tls_create(&runtime_key, destructor);
  if (status)
    return status_to_errno(status);
  *key = runtime_key;
  return 0;
}

int pthread_key_delete(pthread_key_t key) noexcept {
  int status = dos32_tls_delete(key);
  return status == DOS32_THREAD_NO_KEY ? EINVAL : status_to_errno(status);
}

void *pthread_getspecific(pthread_key_t key) noexcept {
  return dos32_tls_get(key);
}

int pthread_setspecific(pthread_key_t key, const void *value) noexcept {
  int status = dos32_tls_set(key, const_cast<void *>(value));
  return status == DOS32_THREAD_NO_KEY ? EINVAL : status_to_errno(status);
}

int pthread_cancel(pthread_t thread) noexcept {
  return thread_status_to_errno(dos32_thread_cancel(thread));
}

int pthread_setcancelstate(int state, int *previous) noexcept {
  if (state != PTHREAD_CANCEL_ENABLE && state != PTHREAD_CANCEL_DISABLE)
    return EINVAL;
  int was_enabled = 0;
  int status = dos32_thread_set_cancel_enabled(state == PTHREAD_CANCEL_ENABLE,
                                               &was_enabled);
  if (status)
    return status_to_errno(status);
  if (previous)
    *previous = was_enabled ? PTHREAD_CANCEL_ENABLE : PTHREAD_CANCEL_DISABLE;
  if (state == PTHREAD_CANCEL_ENABLE)
    pthread_testcancel();
  return 0;
}

int pthread_setcanceltype(int type, int *previous) noexcept {
  if (type == PTHREAD_CANCEL_ASYNCHRONOUS)
    return ENOTSUP;
  if (type != PTHREAD_CANCEL_DEFERRED)
    return EINVAL;
  return status_to_errno(
      dos32_thread_set_cancel_type(type, previous ? previous : nullptr));
}

void pthread_testcancel(void) noexcept {
  if (dos32_thread_cancel_pending())
    pthread_exit(PTHREAD_CANCELED);
}

int pthread_once(pthread_once_t *once,
                 __pthread_once_func_t function) noexcept {
  if (!once || !function)
    return EINVAL;
  if (once->__state == 2)
    return 0;
  int status = dos32_mutex_lock(&once->__lock);
  if (status)
    return status_to_errno(status);
  if (once->__state == 2) {
    (void)dos32_mutex_unlock(&once->__lock);
    return 0;
  }
  if (once->__state != 0) {
    (void)dos32_mutex_unlock(&once->__lock);
    return EINVAL;
  }
  once->__state = 1;
  OnceCleanup cleanup{once};
  __pthread_cleanup_buffer buffer{reset_once, &cleanup, nullptr};
  __dos32_pthread_cleanup_push(&buffer);
  function();
  __dos32_pthread_cleanup_pop(&buffer, 0);
  once->__state = 2;
  return status_to_errno(dos32_mutex_unlock(&once->__lock));
}

int pthread_rwlock_init(pthread_rwlock_t *lock,
                        const pthread_rwlockattr_t *attribute) noexcept {
  if (!lock)
    return EINVAL;
  if (attribute && attribute->pshared != PTHREAD_PROCESS_PRIVATE &&
      attribute->pshared != PTHREAD_PROCESS_SHARED)
    return EINVAL;
  if (attribute && attribute->pshared == PTHREAD_PROCESS_SHARED)
    return ENOTSUP;
  int status = dos32_mutex_init(&lock->__lock);
  if (status)
    return status_to_errno(status);
  status = dos32_condition_init(&lock->__condition);
  if (status)
    return status_to_errno(status);
  lock->__readers = 0;
  lock->__waiting_writers = 0;
  lock->__writer = PTHREAD_NULL;
  for (unsigned slot = 0; slot < DOS32_THREAD_SLOT_COUNT; ++slot)
    lock->__reader_count[slot] = 0;
  return 0;
}

int pthread_rwlock_destroy(pthread_rwlock_t *lock) noexcept {
  if (!lock)
    return EINVAL;
  if (lock->__readers || lock->__waiting_writers || lock->__writer)
    return EBUSY;
  int status = dos32_condition_destroy(&lock->__condition);
  if (status)
    return status_to_errno(status);
  return status_to_errno(dos32_mutex_destroy(&lock->__lock));
}

int pthread_rwlock_rdlock(pthread_rwlock_t *lock) noexcept {
  if (!lock)
    return EINVAL;
  pthread_t self = pthread_self();
  int slot = current_slot();
  if (slot < 0)
    return EINVAL;
  int status = dos32_mutex_lock(&lock->__lock);
  if (status)
    return status_to_errno(status);
  if (lock->__writer == self) {
    (void)dos32_mutex_unlock(&lock->__lock);
    return EDEADLK;
  }
  while (lock->__writer || lock->__waiting_writers) {
    status = dos32_condition_wait(&lock->__condition, &lock->__lock);
    if (status) {
      (void)dos32_mutex_unlock(&lock->__lock);
      return status_to_errno(status);
    }
  }
  ++lock->__readers;
  ++lock->__reader_count[slot];
  return status_to_errno(dos32_mutex_unlock(&lock->__lock));
}

int pthread_rwlock_wrlock(pthread_rwlock_t *lock) noexcept {
  if (!lock)
    return EINVAL;
  pthread_t self = pthread_self();
  int slot = current_slot();
  if (slot < 0)
    return EINVAL;
  if (lock->__writer == self || lock->__reader_count[slot])
    return EDEADLK;
  int status = dos32_mutex_lock(&lock->__lock);
  if (status)
    return status_to_errno(status);
  ++lock->__waiting_writers;
  while (lock->__writer || lock->__readers) {
    status = dos32_condition_wait(&lock->__condition, &lock->__lock);
    if (status) {
      --lock->__waiting_writers;
      (void)dos32_condition_broadcast(&lock->__condition);
      (void)dos32_mutex_unlock(&lock->__lock);
      return status_to_errno(status);
    }
  }
  --lock->__waiting_writers;
  lock->__writer = self;
  return status_to_errno(dos32_mutex_unlock(&lock->__lock));
}

int pthread_rwlock_unlock(pthread_rwlock_t *lock) noexcept {
  if (!lock)
    return EINVAL;
  pthread_t self = pthread_self();
  int slot = current_slot();
  if (slot < 0)
    return EINVAL;
  int status = dos32_mutex_lock(&lock->__lock);
  if (status)
    return status_to_errno(status);
  if (lock->__writer == self) {
    lock->__writer = PTHREAD_NULL;
  } else if (lock->__reader_count[slot]) {
    --lock->__reader_count[slot];
    --lock->__readers;
  } else {
    (void)dos32_mutex_unlock(&lock->__lock);
    return EPERM;
  }
  status = dos32_condition_broadcast(&lock->__condition);
  int unlock_status = dos32_mutex_unlock(&lock->__lock);
  return status_to_errno(status ? status : unlock_status);
}

int pthread_sigmask(int how, const sigset_t *set, sigset_t *old_set) noexcept {
  if (sigprocmask) {
    const int saved_errno = errno;
    const int result = sigprocmask(how, set, old_set);
    const int error = result == 0 ? 0 : errno;
    errno = saved_errno;
    return error;
  }

  int slot = current_slot();
  if (slot < 0)
    return EINVAL;
  if (!set) {
    if (old_set)
      set_signal_set(old_set, SignalMasks[slot]);
    return 0;
  }
  if (how != SIG_BLOCK && how != SIG_UNBLOCK && how != SIG_SETMASK)
    return EINVAL;
  uint32_t requested = get_signal_set(set);
  if (requested & ~supported_thread_signal_mask())
    return ENOTSUP;
  if (old_set)
    set_signal_set(old_set, SignalMasks[slot]);
  switch (how) {
  case SIG_BLOCK:
    SignalMasks[slot] |= requested;
    break;
  case SIG_UNBLOCK:
    SignalMasks[slot] &= ~requested;
    break;
  case SIG_SETMASK:
    SignalMasks[slot] = requested;
    break;
  }
  return 0;
}

int pthread_kill(pthread_t thread, int signal_number) noexcept {
  if (!dos32_thread_exists(thread))
    return ESRCH;
  if (!signal_number)
    return 0;
  if (signal_number != SIGVTALRM)
    return EINVAL;
  return status_to_errno(dos32_thread_queue_signal(thread, signal_number));
}

} // extern "C"

extern "C" void __dos32_libc_dispatch_thread_signal(int) __attribute__((weak));

extern "C" int __dos32_pthread_poll_interrupt(void) noexcept {
  dos32_thread_yield();
  pthread_testcancel();
  int signal_number = 0;
  if (dos32_thread_take_signal(&signal_number) != DOS32_THREAD_OK)
    return 0;
  int slot = current_slot();
  if (slot < 0)
    return EINVAL;
  uint32_t bit = signal_bit(signal_number);
  uint32_t mask = SignalMasks[slot];
  if (sigprocmask) {
    sigset_t current_mask;
    if (sigprocmask(SIG_BLOCK, nullptr, &current_mask) == 0)
      mask = get_signal_set(&current_mask);
  }
  if (mask & bit) {
    (void)dos32_thread_queue_signal(dos32_thread_self(), signal_number);
    return 0;
  }
  if (signal_number != SIGVTALRM || !__dos32_libc_dispatch_thread_signal) {
    (void)dos32_thread_queue_signal(dos32_thread_self(), signal_number);
    return ENOTSUP;
  }
  __dos32_libc_dispatch_thread_signal(signal_number);
  return EINTR;
}
