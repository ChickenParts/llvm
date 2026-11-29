// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/select.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

extern int __dos32_pthread_poll_interrupt(void);

static pthread_mutex_t Gate = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t GateCondition = PTHREAD_COND_INITIALIZER;
static volatile int GateReady;
static volatile int GateRelease;
static int GateResult;

static pthread_mutex_t CancelMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t CancelCondition = PTHREAD_COND_INITIALIZER;
static volatile int CancelReady;
static volatile int CancelCleanupRan;

static pthread_mutex_t RWGuard = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t RWCondition = PTHREAD_COND_INITIALIZER;
static pthread_rwlock_t RWLock = PTHREAD_RWLOCK_INITIALIZER;
static volatile int ReaderReady;
static volatile int ReaderRelease;
static volatile int ReaderReleased;
static volatile int WriterEntered;
static volatile int WriterEnteredEarly;

static pthread_mutex_t DetachedMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t DetachedCondition = PTHREAD_COND_INITIALIZER;
static volatile int DetachedDone;

static pthread_mutex_t ErrnoMutex = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t ErrnoCondition = PTHREAD_COND_INITIALIZER;
static volatile int ErrnoReady;
static volatile int ErrnoRelease;
static volatile int ErrnoFinished;
static volatile int ErrnoWorkerFailed;

static pthread_once_t Once = PTHREAD_ONCE_INIT;
static volatile int OnceCalls;
static pthread_key_t TSSKey;
static volatile int TSSDestructorCalls;
static int TSSValue;
static volatile int SignalHandlerCalls;
static volatile int WaitEntered;
static unsigned char CustomStack[32768];

static void once_function(void) { ++OnceCalls; }

static void tss_destructor(void *value) {
  if (value != &TSSValue)
    TSSDestructorCalls = -100;
  ++TSSDestructorCalls;
  if (TSSDestructorCalls < 2)
    (void)pthread_setspecific(TSSKey, value);
}

static void signal_handler(int signal_number) {
  if (signal_number == SIGVTALRM)
    ++SignalHandlerCalls;
}

static void cancel_cleanup(void *argument) {
  int *ran = (int *)argument;
  *ran = 1;
  (void)pthread_mutex_unlock(&CancelMutex);
}

extern unsigned char __llvm_libc_heap_limit[], __dos32_stack_top[];

static int check_stack_extent(pthread_t id, void *local, void *expected,
                              size_t expected_size) {
  pthread_attr_t attribute;
  void *base = 0;
  size_t size = 0, guard = 1;
  if (pthread_getattr_np(id, &attribute) ||
      pthread_attr_getstack(&attribute, &base, &size) ||
      pthread_attr_getguardsize(&attribute, &guard) || guard || !base || !size)
    return 1;
  uintptr_t low = (uintptr_t)base, address = (uintptr_t)local;
  if (low > UINTPTR_MAX - size || address < low || address >= low + size)
    return 2;
  if (expected && (base != expected || size != expected_size))
    return 3;
  return pthread_attr_destroy(&attribute);
}

static void *stack_query_worker(void *expected) {
  volatile char local = 0;
  return (void *)(uintptr_t)check_stack_extent(
      pthread_self(), (void *)&local, expected,
      expected ? sizeof(CustomStack) : 0);
}

static void *echo_worker(void *argument) { return argument; }

static void *simple_worker(void *argument) {
  if (!pthread_equal(pthread_self(), pthread_self()))
    return (void *)1;
  if (pthread_once(&Once, once_function) != 0)
    return (void *)2;
  if (pthread_setspecific(TSSKey, &TSSValue) != 0)
    return (void *)3;
  return argument;
}

static void *gate_worker(void *argument) {
  (void)argument;
  if (pthread_mutex_lock(&Gate) != 0)
    return (void *)1;
  GateReady = 1;
  if (pthread_cond_signal(&GateCondition) != 0) {
    (void)pthread_mutex_unlock(&Gate);
    return (void *)2;
  }
  while (!GateRelease) {
    if (pthread_cond_wait(&GateCondition, &Gate) != 0) {
      (void)pthread_mutex_unlock(&Gate);
      return (void *)3;
    }
  }
  GateResult = 73;
  if (pthread_mutex_unlock(&Gate) != 0)
    return (void *)4;
  return &GateResult;
}

static void *reader_worker(void *argument) {
  (void)argument;
  if (pthread_rwlock_rdlock(&RWLock) != 0)
    return (void *)1;
  if (pthread_mutex_lock(&RWGuard) != 0)
    return (void *)2;
  ReaderReady = 1;
  (void)pthread_cond_signal(&RWCondition);
  while (!ReaderRelease) {
    if (pthread_cond_wait(&RWCondition, &RWGuard) != 0) {
      (void)pthread_mutex_unlock(&RWGuard);
      (void)pthread_rwlock_unlock(&RWLock);
      return (void *)3;
    }
  }
  (void)pthread_mutex_unlock(&RWGuard);
  if (pthread_rwlock_unlock(&RWLock) != 0)
    return (void *)4;
  ReaderReleased = 1;
  return 0;
}

static void *writer_worker(void *argument) {
  (void)argument;
  if (pthread_rwlock_wrlock(&RWLock) != 0)
    return (void *)1;
  if (!ReaderReleased)
    WriterEnteredEarly = 1;
  WriterEntered = 1;
  if (pthread_rwlock_unlock(&RWLock) != 0)
    return (void *)2;
  return 0;
}

static volatile int ImmediateCancelCleanupRan;
static pthread_t ImmediateCancelTarget;

static void *immediate_cancel_join_worker(void *argument) {
  pthread_cleanup_push(cancel_cleanup, argument);
  (void)pthread_cancel(pthread_self());
  (void)pthread_join(ImmediateCancelTarget, 0);
  pthread_cleanup_pop(0);
  return 0;
}

static void *cancel_worker(void *argument) {
  pthread_mutex_lock(&CancelMutex);
  pthread_cleanup_push(cancel_cleanup, argument);
  CancelReady = 1;
  pthread_cond_signal(&CancelCondition);
  for (;;)
    pthread_cond_wait(&CancelCondition, &CancelMutex);
  pthread_cleanup_pop(0);
  return 0;
}

static void *detached_worker(void *argument) {
  (void)argument;
  pthread_mutex_lock(&DetachedMutex);
  DetachedDone = 1;
  pthread_cond_signal(&DetachedCondition);
  pthread_mutex_unlock(&DetachedMutex);
  return 0;
}

static void *errno_worker(void *argument) {
  int expected = (int)(long)argument;
  pthread_mutex_lock(&ErrnoMutex);
  errno = expected;
  ++ErrnoReady;
  pthread_cond_broadcast(&ErrnoCondition);
  while (!ErrnoRelease)
    pthread_cond_wait(&ErrnoCondition, &ErrnoMutex);
  if (errno != expected)
    ErrnoWorkerFailed = 1;
  ++ErrnoFinished;
  pthread_cond_broadcast(&ErrnoCondition);
  pthread_mutex_unlock(&ErrnoMutex);
  return 0;
}

static void *signal_worker(void *argument) {
  (void)argument;
  if (__dos32_pthread_poll_interrupt() != 0)
    return (void *)1;
  sigset_t set;
  if (sigemptyset(&set) != 0 || sigaddset(&set, SIGVTALRM) != 0 ||
      pthread_sigmask(SIG_UNBLOCK, &set, 0) != 0)
    return (void *)2;
  if (__dos32_pthread_poll_interrupt() != EINTR)
    return (void *)3;
  return 0;
}

static void *interrupted_poll_worker(void *argument) {
  struct pollfd fd = {.fd = *(const int *)argument, .events = POLLIN};
  WaitEntered = 1;
  int ready = poll(&fd, 1, 1000);
  return ready == -1 && errno == EINTR ? 0 : (void *)1;
}

static void *readable_poll_worker(void *argument) {
  struct pollfd fd = {.fd = *(const int *)argument, .events = POLLIN};
  WaitEntered = 1;
  int ready = poll(&fd, 1, 1000);
  char byte = 0;
  return ready == 1 && (fd.revents & POLLIN) && read(fd.fd, &byte, 1) == 1 &&
                 byte == 'x'
             ? 0
             : (void *)1;
}

static void *readable_select_worker(void *argument) {
  const int fd = *(const int *)argument;
  fd_set read_set;
  FD_ZERO(&read_set);
  FD_SET(fd, &read_set);
  struct timeval timeout = {.tv_sec = 1, .tv_usec = 0};
  WaitEntered = 1;
  int ready = select(fd + 1, &read_set, 0, 0, &timeout);
  char byte = 0;
  return ready == 1 && FD_ISSET(fd, &read_set) && read(fd, &byte, 1) == 1 &&
                 byte == 'y'
             ? 0
             : (void *)1;
}

struct PipeWait {
  int fd;
  int writing;
};

static void *stale_pipe_worker(void *argument) {
  const struct PipeWait *wait = argument;
  char byte = 'w';
  WaitEntered = 1;
  ssize_t result = wait->writing ? write(wait->fd, &byte, 1)
                                 : read(wait->fd, &byte, 1);
  return result == -1 && errno == EBADF ? 0 : (void *)1;
}

static int fill_pipe(int fd) {
  const int flags = fcntl(fd, F_GETFL);
  if (flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) != 0)
    return 1;
  const char data[256] = {0};
  for (int attempt = 0; attempt < 64; ++attempt)
    if (write(fd, data, sizeof(data)) < 0)
      return errno != EAGAIN || fcntl(fd, F_SETFL, flags) != 0;
  return 1;
}

static int check_pipe_reuse(int writing) {
  int original[2], replacement[2];
  if (pipe(original) != 0 || (writing && fill_pipe(original[1])))
    return 1;
  struct PipeWait wait = {original[writing], writing};
  pthread_t thread;
  WaitEntered = 0;
  if (pthread_create(&thread, 0, stale_pipe_worker, &wait) != 0)
    return 1;
  dos32_thread_yield();
  if (!WaitEntered || close(original[0]) != 0 || close(original[1]) != 0 ||
      pipe(replacement) != 0 || replacement[writing] != wait.fd)
    return 1;
  if (!writing && write(replacement[1], "z", 1) != 1)
    return 1;
  void *result;
  if (pthread_join(thread, &result) != 0 || result)
    return 1;
  struct pollfd fd = {.fd = replacement[0], .events = POLLIN};
  if (poll(&fd, 1, 0) != !writing)
    return 1;
  return close(replacement[0]) != 0 || close(replacement[1]) != 0;
}

static int wait_until(struct timespec *deadline, clockid_t clock) {
  if (clock_gettime(clock, deadline) != 0)
    return 1;
  deadline->tv_nsec += 20000000L;
  if (deadline->tv_nsec >= 1000000000L) {
    ++deadline->tv_sec;
    deadline->tv_nsec -= 1000000000L;
  }
  return 0;
}

#define FAIL(code)                                                             \
  do {                                                                         \
    printf("PTHREAD FAIL %d\n", (code));                                       \
    return 1;                                                                  \
  } while (0)
#define CHECK(condition, code)                                                 \
  do {                                                                         \
    if (!(condition))                                                          \
      FAIL(code);                                                              \
  } while (0)

int main(void) {
  pthread_t thread;
  void *result = 0;
  CHECK(pthread_self() != PTHREAD_NULL, 1);
  volatile char local = 0;
  CHECK(check_stack_extent(pthread_self(), (void *)&local,
                           __llvm_libc_heap_limit,
                           (size_t)((uintptr_t)__dos32_stack_top -
                                    (uintptr_t)__llvm_libc_heap_limit)) == 0,
        120);
  pthread_attr_t observed;
  void *base = 0;
  size_t size = 0;
  CHECK(pthread_getattr_np(PTHREAD_NULL, &observed) == ESRCH, 121);
  CHECK(pthread_getattr_np(pthread_self(), 0) == EINVAL, 122);
  CHECK(pthread_attr_getstack(0, &base, &size) == EINVAL, 123);
  CHECK(pthread_attr_getguardsize(0, &size) == EINVAL, 124);
  CHECK(pthread_attr_init(&observed) == 0 &&
            pthread_attr_getstack(&observed, 0, &size) == EINVAL &&
            pthread_attr_getstack(&observed, &base, 0) == EINVAL &&
            pthread_attr_getguardsize(&observed, 0) == EINVAL &&
            pthread_attr_destroy(&observed) == 0,
        134);
  errno = EDOM;
  CHECK(pthread_getattr_np(PTHREAD_NULL, &observed) == ESRCH && errno == EDOM,
        135);
  CHECK(pthread_attr_init(&observed) == 0 &&
            pthread_attr_getstack(&observed, &base, &size) == 0 && base == 0 &&
            size >= PTHREAD_STACK_MIN && pthread_attr_destroy(&observed) == 0,
        136);
  const size_t default_size = size;
  CHECK(pthread_create(&thread, 0, stack_query_worker, 0) == 0, 125);
  CHECK(pthread_getattr_np(thread, &observed) == 0 &&
            pthread_attr_getstack(&observed, &base, &size) == 0 && base &&
            size == default_size,
        126);
  CHECK(pthread_attr_destroy(&observed) == 0, 127);
  CHECK(pthread_join(thread, &result) == 0 && result == 0, 128);
  CHECK(pthread_getattr_np(thread, &observed) == ESRCH, 129);
  CHECK(pthread_attr_init(&observed) == 0 &&
            pthread_attr_setstack(&observed, CustomStack,
                                  sizeof(CustomStack)) == 0 &&
            pthread_create(&thread, &observed, stack_query_worker,
                           CustomStack) == 0,
        130);
  CHECK(pthread_attr_destroy(&observed) == 0, 131);
  CHECK(pthread_getattr_np(thread, &observed) == 0 &&
            pthread_attr_getstack(&observed, &base, &size) == 0 &&
            base == CustomStack && size == sizeof(CustomStack),
        132);
  CHECK(pthread_attr_destroy(&observed) == 0 &&
            pthread_join(thread, &result) == 0 && result == 0,
        133);

  int previous_cancel_state = -1;
  CHECK(pthread_setcancelstate(PTHREAD_CANCEL_DISABLE,
                               &previous_cancel_state) == 0 &&
            previous_cancel_state == PTHREAD_CANCEL_ENABLE,
        93);
  CHECK(pthread_setcancelstate(PTHREAD_CANCEL_ENABLE, &previous_cancel_state) ==
                0 &&
            previous_cancel_state == PTHREAD_CANCEL_DISABLE,
        94);
  CHECK(pthread_key_create(&TSSKey, tss_destructor) == 0, 2);
  CHECK(pthread_create(&thread, 0, simple_worker, (void *)0x1234) == 0, 3);
  CHECK(!pthread_equal(thread, pthread_self()), 4);
  CHECK(pthread_join(thread, &result) == 0 && result == (void *)0x1234, 5);
  CHECK(TSSDestructorCalls == 2, 6);
  CHECK(pthread_key_delete(TSSKey) == 0, 7);
  CHECK(pthread_setspecific(TSSKey, &TSSValue) == EINVAL, 8);

  pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;
  CHECK(pthread_mutex_lock(&mutex) == 0, 9);
  CHECK(pthread_mutex_trylock(&mutex) == EBUSY, 10);
  CHECK(pthread_mutex_unlock(&mutex) == 0, 11);
  CHECK(pthread_mutex_destroy(&mutex) == 0, 12);
  pthread_mutexattr_t mutex_attribute;
  CHECK(pthread_mutexattr_init(&mutex_attribute) == 0, 13);
  CHECK(pthread_mutexattr_settype(&mutex_attribute, PTHREAD_MUTEX_RECURSIVE) ==
            0,
        14);
  CHECK(pthread_mutex_init(&mutex, &mutex_attribute) == 0, 15);
  CHECK(pthread_mutex_lock(&mutex) == 0 && pthread_mutex_lock(&mutex) == 0, 16);
  CHECK(pthread_mutex_unlock(&mutex) == 0 && pthread_mutex_unlock(&mutex) == 0,
        17);
  CHECK(pthread_mutex_destroy(&mutex) == 0, 18);
  CHECK(pthread_mutexattr_destroy(&mutex_attribute) == 0, 19);

  CHECK(pthread_mutex_lock(&Gate) == 0, 20);
  CHECK(pthread_create(&thread, 0, gate_worker, 0) == 0, 21);
  while (!GateReady)
    CHECK(pthread_cond_wait(&GateCondition, &Gate) == 0, 22);
  CHECK(pthread_mutex_trylock(&Gate) == EBUSY, 23);
  GateRelease = 1;
  CHECK(pthread_cond_broadcast(&GateCondition) == 0, 24);
  CHECK(pthread_mutex_unlock(&Gate) == 0, 25);
  CHECK(pthread_join(thread, &result) == 0 && result == &GateResult &&
            GateResult == 73,
        26);

  pthread_condattr_t condition_attribute;
  pthread_cond_t timed_condition;
  struct timespec deadline;
  CHECK(pthread_condattr_init(&condition_attribute) == 0, 27);
  CHECK(pthread_condattr_setclock(&condition_attribute, CLOCK_MONOTONIC) == 0,
        28);
  CHECK(pthread_cond_init(&timed_condition, &condition_attribute) == 0, 29);
  CHECK(wait_until(&deadline, CLOCK_MONOTONIC) == 0, 30);
  CHECK(pthread_mutex_lock(&mutex) == 0, 31);
  CHECK(pthread_cond_timedwait(&timed_condition, &mutex, &deadline) ==
            ETIMEDOUT,
        32);
  CHECK(pthread_mutex_trylock(&mutex) == EBUSY, 33);
  CHECK(pthread_mutex_unlock(&mutex) == 0, 34);
  CHECK(pthread_cond_destroy(&timed_condition) == 0, 35);
  CHECK(pthread_condattr_destroy(&condition_attribute) == 0, 36);

  pthread_t reader;
  pthread_t writer;
  CHECK(pthread_create(&reader, 0, reader_worker, 0) == 0, 37);
  CHECK(pthread_mutex_lock(&RWGuard) == 0, 38);
  while (!ReaderReady)
    CHECK(pthread_cond_wait(&RWCondition, &RWGuard) == 0, 39);
  CHECK(pthread_create(&writer, 0, writer_worker, 0) == 0, 40);
  ReaderRelease = 1;
  pthread_cond_broadcast(&RWCondition);
  pthread_mutex_unlock(&RWGuard);
  CHECK(pthread_join(reader, &result) == 0 && result == 0, 41);
  CHECK(pthread_join(writer, &result) == 0 && result == 0, 42);
  CHECK(WriterEntered && !WriterEnteredEarly, 43);
  CHECK(pthread_rwlock_destroy(&RWLock) == 0, 44);

  CHECK(pthread_mutex_lock(&CancelMutex) == 0, 45);
  CHECK(pthread_create(&thread, 0, cancel_worker, (void *)&CancelCleanupRan) ==
            0,
        46);
  while (!CancelReady)
    CHECK(pthread_cond_wait(&CancelCondition, &CancelMutex) == 0, 47);
  CHECK(pthread_cancel(thread) == 0, 48);
  CHECK(pthread_mutex_unlock(&CancelMutex) == 0, 49);
  CHECK(pthread_join(thread, &result) == 0 && result == PTHREAD_CANCELED, 50);
  CHECK(CancelCleanupRan, 51);
  CHECK(pthread_create(&ImmediateCancelTarget, 0, simple_worker,
                       (void *)0x9876) == 0,
        95);
  CHECK(pthread_create(&thread, 0, immediate_cancel_join_worker,
                       (void *)&ImmediateCancelCleanupRan) == 0,
        96);
  CHECK(pthread_join(thread, &result) == 0 && result == PTHREAD_CANCELED, 97);
  CHECK(ImmediateCancelCleanupRan, 98);
  CHECK(pthread_join(ImmediateCancelTarget, 0) == 0, 99);

  pthread_attr_t stack_attribute;
  CHECK(pthread_attr_init(&stack_attribute) == 0, 52);
  CustomStack[0] = 0x5a;
  CHECK(pthread_attr_setstack(&stack_attribute, CustomStack,
                              sizeof(CustomStack)) == 0,
        53);
  CHECK(pthread_create(&thread, &stack_attribute, echo_worker,
                       (void *)0x4321) == 0,
        54);
  CHECK(pthread_join(thread, &result) == 0 && result == (void *)0x4321, 55);
  CHECK(CustomStack[0] == 0x5a, 56);
  CHECK(pthread_attr_destroy(&stack_attribute) == 0, 57);

  pthread_attr_init(&stack_attribute);
  CHECK(pthread_attr_setdetachstate(&stack_attribute,
                                    PTHREAD_CREATE_DETACHED) == 0,
        58);
  CHECK(pthread_mutex_lock(&DetachedMutex) == 0, 59);
  CHECK(pthread_create(&thread, &stack_attribute, detached_worker, 0) == 0, 60);
  while (!DetachedDone)
    CHECK(pthread_cond_wait(&DetachedCondition, &DetachedMutex) == 0, 61);
  CHECK(pthread_mutex_unlock(&DetachedMutex) == 0, 62);
  CHECK(pthread_attr_destroy(&stack_attribute) == 0, 63);

  pthread_t errno_threads[2];
  CHECK(pthread_mutex_lock(&ErrnoMutex) == 0, 64);
  CHECK(pthread_create(&errno_threads[0], 0, errno_worker,
                       (void *)(long)EAGAIN) == 0,
        65);
  CHECK(pthread_create(&errno_threads[1], 0, errno_worker,
                       (void *)(long)ETIMEDOUT) == 0,
        66);
  while (ErrnoReady != 2)
    CHECK(pthread_cond_wait(&ErrnoCondition, &ErrnoMutex) == 0, 67);
  errno = EINVAL;
  ErrnoRelease = 1;
  pthread_cond_broadcast(&ErrnoCondition);
  while (ErrnoFinished != 2)
    CHECK(pthread_cond_wait(&ErrnoCondition, &ErrnoMutex) == 0, 68);
  CHECK(!ErrnoWorkerFailed && errno == EINVAL, 69);
  pthread_mutex_unlock(&ErrnoMutex);
  CHECK(pthread_join(errno_threads[0], 0) == 0, 70);
  CHECK(pthread_join(errno_threads[1], 0) == 0, 71);

  CHECK(signal(SIGVTALRM, signal_handler) != SIG_ERR, 72);
  sigset_t blocked;
  sigset_t old_mask;
  CHECK(sigemptyset(&blocked) == 0 && sigaddset(&blocked, SIGVTALRM) == 0, 73);
  int saved_errno = errno;
  errno = EDOM;
  CHECK(pthread_sigmask(42, &blocked, 0) == EINVAL && errno == EDOM, 110);
  errno = saved_errno;
  CHECK(pthread_sigmask(SIG_BLOCK, &blocked, &old_mask) == 0, 74);
  CHECK(pthread_sigmask(0, 0, &blocked) == 0, 75);
  CHECK(sigismember(&blocked, SIGVTALRM) == 1, 76);
  CHECK(pthread_create(&thread, 0, signal_worker, 0) == 0, 77);
  CHECK(pthread_kill(thread, SIGVTALRM) == 0, 78);
  CHECK(pthread_join(thread, &result) == 0 && result == 0, 79);
  CHECK(SignalHandlerCalls == 1, 80);
  CHECK(pthread_sigmask(SIG_SETMASK, &old_mask, 0) == 0, 81);

  CHECK(OnceCalls == 1, 82);
  CHECK(pthread_cond_destroy(&GateCondition) == 0, 83);
  CHECK(pthread_cond_destroy(&CancelCondition) == 0, 84);
  CHECK(pthread_cond_destroy(&RWCondition) == 0, 85);
  CHECK(pthread_cond_destroy(&DetachedCondition) == 0, 86);
  CHECK(pthread_cond_destroy(&ErrnoCondition) == 0, 87);
  CHECK(pthread_mutex_destroy(&Gate) == 0, 88);
  CHECK(pthread_mutex_destroy(&CancelMutex) == 0, 89);
  CHECK(pthread_mutex_destroy(&RWGuard) == 0, 90);
  CHECK(pthread_mutex_destroy(&DetachedMutex) == 0, 91);
  CHECK(pthread_mutex_destroy(&ErrnoMutex) == 0, 92);
  int endpoints[2];
  CHECK(pipe(endpoints) == 0, 93);
  struct stat pipe_stat;
  CHECK(fstat(endpoints[0], &pipe_stat) == 0 && S_ISFIFO(pipe_stat.st_mode),
        105);
  CHECK(fstat(endpoints[1], &pipe_stat) == 0 && S_ISFIFO(pipe_stat.st_mode),
        106);
  CHECK(lseek(endpoints[0], 0, SEEK_SET) == -1 && errno == ESPIPE, 107);
  CHECK(pthread_create(&thread, 0, interrupted_poll_worker, endpoints) == 0, 94);
  dos32_thread_yield();
  CHECK(WaitEntered && pthread_kill(thread, SIGVTALRM) == 0, 95);
  CHECK(pthread_join(thread, &result) == 0 && result == 0, 96);
  CHECK(SignalHandlerCalls == 2, 97);

  WaitEntered = 0;
  CHECK(pthread_create(&thread, 0, readable_poll_worker, endpoints) == 0, 98);
  dos32_thread_yield();
  CHECK(WaitEntered && write(endpoints[1], "x", 1) == 1, 99);
  CHECK(pthread_join(thread, &result) == 0 && result == 0, 100);

  WaitEntered = 0;
  CHECK(pthread_create(&thread, 0, readable_select_worker, endpoints) == 0, 101);
  dos32_thread_yield();
  CHECK(WaitEntered && write(endpoints[1], "y", 1) == 1, 102);
  CHECK(pthread_join(thread, &result) == 0 && result == 0, 103);
  CHECK(close(endpoints[0]) == 0 && close(endpoints[1]) == 0, 104);
  CHECK(check_pipe_reuse(0) == 0, 108);
  CHECK(check_pipe_reuse(1) == 0, 109);
  puts("DOS32 PTHREAD PASS");
  return 37;
}
