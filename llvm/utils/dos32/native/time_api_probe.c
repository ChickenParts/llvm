// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <time.h>
#include <unistd.h>
#ifdef TEST_PTHREAD
#include <dos32/thread_runtime.h>
#include <pthread.h>
static pthread_t sleeping_thread;
static volatile int worker_ran;
static volatile int timer_handled;
static int worker_delay;
static void timer_handler(int s) {
  if (s == SIGVTALRM)
    ++timer_handled;
}
static void *interrupt_worker(void *unused) {
  (void)unused;
  if (worker_delay) {
    struct timespec start, now;
    if (clock_gettime(CLOCK_MONOTONIC, &start))
      return (void *)1;
    do {
      dos32_thread_yield();
      if (clock_gettime(CLOCK_MONOTONIC, &now))
        return (void *)1;
    } while (now.tv_sec - start.tv_sec < 1 ||
             (now.tv_sec - start.tv_sec == 1 && now.tv_nsec < start.tv_nsec));
  }
  worker_ran = 1;
  pthread_kill(sleeping_thread, SIGVTALRM);
  return NULL;
}
#endif
extern volatile int __llvm_libc_dos_pending_signal;
static volatile int handled;
static void handler(int s) {
  if (s == SIGINT)
    ++handled;
}
int main(void) {
  struct timespec res, start, end;
  if (clock_getres(CLOCK_REALTIME, &res) || res.tv_sec ||
      res.tv_nsec != 10000000L)
    return 1;
  if (clock_getres(CLOCK_MONOTONIC, &res) || res.tv_sec ||
      res.tv_nsec != 54925402L)
    return 2;
  if (clock_getres(CLOCK_MONOTONIC, NULL))
    return 3;
  errno = 0;
  if (clock_getres((clockid_t)-1, NULL) != -1 || errno != EINVAL)
    return 4;
  errno = 0;
  if (clock() != (clock_t)-1 || errno != ENOTSUP)
    return 5;
  if (sleep(0) || clock_gettime(CLOCK_MONOTONIC, &start) || sleep(1) ||
      clock_gettime(CLOCK_MONOTONIC, &end))
    return 6;
  if (end.tv_sec - start.tv_sec < 1)
    return 7;
  if (signal(SIGINT, handler) == SIG_ERR)
    return 8;
  __llvm_libc_dos_pending_signal = 1;
  if (sleep(UINT_MAX) != UINT_MAX || handled != 1)
    return 9;
  if (signal(SIGINT, SIG_IGN) == SIG_ERR)
    return 10;
  __llvm_libc_dos_pending_signal = 1;
  if (sleep(1) || handled != 1)
    return 11;
  if (signal(SIGINT, handler) == SIG_ERR)
    return 12;
  sigset_t mask;
  if (sigemptyset(&mask) || sigaddset(&mask, SIGINT) ||
      sigprocmask(SIG_BLOCK, &mask, NULL))
    return 13;
  __llvm_libc_dos_pending_signal = 1;
  if (sleep(1) || handled != 1 || sigprocmask(SIG_UNBLOCK, &mask, NULL) ||
      handled != 2)
    return 14;
#ifdef TEST_PTHREAD
  if (signal(SIGVTALRM, timer_handler) == SIG_ERR)
    return 15;
  sleeping_thread = pthread_self();
  pthread_t worker;
  if (pthread_create(&worker, NULL, interrupt_worker, NULL))
    return 16;
  if (sleep(UINT_MAX) != UINT_MAX || !worker_ran || !timer_handled)
    return 17;
  if (pthread_join(worker, NULL))
    return 18;
  worker_delay = 1;
  if (pthread_create(&worker, NULL, interrupt_worker, NULL))
    return 19;
  unsigned remaining = sleep(3);
  void *worker_result;
  if (!remaining || remaining > 2 || timer_handled != 2 ||
      pthread_join(worker, &worker_result) || worker_result)
    return 20;
#endif
  struct timespec request = {0, 150000000};
  if (clock_gettime(CLOCK_MONOTONIC, &start) || nanosleep(&request, NULL) ||
      clock_gettime(CLOCK_MONOTONIC, &end) ||
      (end.tv_sec - start.tv_sec) * 1000000000 + end.tv_nsec - start.tv_nsec <
          request.tv_nsec)
    return 21;
  request.tv_nsec = 1000000000;
  if (nanosleep(&request, NULL) != -1 || errno != EINVAL)
    return 22;
  request = (struct timespec){3, 500000000};
  __llvm_libc_dos_pending_signal = 1;
  if (nanosleep(&request, &request) != -1 || errno != EINTR || handled != 3 ||
      request.tv_sec < 0 || request.tv_sec > 3 || request.tv_nsec < 0 ||
      request.tv_nsec >= 1000000000 ||
      (request.tv_sec == 3 && request.tv_nsec > 500000000) ||
      (!request.tv_sec && !request.tv_nsec))
    return 23;
  puts("DOS32 TIME API PASS");
  return 37;
}
