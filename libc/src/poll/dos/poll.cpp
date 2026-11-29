// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "src/poll/poll.h"

#include "hdr/errno_macros.h"
#include "hdr/time_macros.h"
#include "hdr/types/struct_timespec.h"
#include "include/llvm-libc-macros/dos/poll-macros.h"
#include "src/__support/CPP/limits.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/time/clock_gettime.h"

namespace LIBC_NAMESPACE_DECL {
namespace {

constexpr long NANOSECONDS_PER_SECOND = 1000000000L;

int fail(int error) {
  libc_errno = error;
  return -1;
}

bool isExpired(const timespec &now, const timespec &deadline) {
  return now.tv_sec > deadline.tv_sec ||
         (now.tv_sec == deadline.tv_sec && now.tv_nsec >= deadline.tv_nsec);
}

void addTimeout(int milliseconds, timespec &deadline) {
  using TimeType = decltype(deadline.tv_sec);
  constexpr TimeType MAX_TIME = cpp::numeric_limits<TimeType>::max();
  const TimeType seconds = milliseconds / 1000;
  if (seconds > MAX_TIME - deadline.tv_sec) {
    deadline.tv_sec = MAX_TIME;
    deadline.tv_nsec = NANOSECONDS_PER_SECOND - 1;
    return;
  }
  deadline.tv_sec += seconds;
  const long nanoseconds = deadline.tv_nsec + (milliseconds % 1000) * 1000000L;
  if (nanoseconds >= NANOSECONDS_PER_SECOND) {
    if (deadline.tv_sec == MAX_TIME) {
      deadline.tv_nsec = NANOSECONDS_PER_SECOND - 1;
      return;
    }
    ++deadline.tv_sec;
    deadline.tv_nsec = nanoseconds - NANOSECONDS_PER_SECOND;
    return;
  }
  deadline.tv_nsec = nanoseconds;
}

extern "C" int __dos32_pthread_poll_interrupt(void) __attribute__((weak));

int yieldForPoll() {
  if (!__dos32_pthread_poll_interrupt)
    return 0;
  const int result = __dos32_pthread_poll_interrupt();
  return result > 0 ? -result : 0;
}

} // namespace

LLVM_LIBC_FUNCTION(int, poll, (pollfd * fds, nfds_t nfds, int timeout)) {
  if (nfds && !fds)
    return fail(EFAULT);
  if (nfds > static_cast<nfds_t>(cpp::numeric_limits<int>::max()))
    return fail(EINVAL);

  const bool infinite = timeout < 0;
  const bool no_wait = timeout == 0;
  timespec deadline{};
  if (!infinite && !no_wait) {
    if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &deadline) != 0)
      return -1;
    addTimeout(timeout, deadline);
  }

  for (;;) {
    int ready_count = 0;
    for (nfds_t i = 0; i < nfds; ++i) {
      auto &entry = fds[i];
      entry.revents = 0;
      if (entry.fd < 0)
        continue;

      bool read_ready = false;
      bool write_ready = false;
      bool hangup = false;
      bool error = false;
      const bool want_read =
          (entry.events & (POLLIN | POLLRDNORM | POLLRDBAND)) != 0;
      const bool want_write =
          (entry.events & (POLLOUT | POLLWRNORM | POLLWRBAND)) != 0;
      const int result =
          dos::queryHandleReadiness(entry.fd, want_read, want_write, read_ready,
                                    write_ready, &hangup, &error);
      if (result == -EBADF) {
        entry.revents = POLLNVAL;
      } else if (result < 0) {
        return fail(-result);
      } else {
        if (read_ready)
          entry.revents |= entry.events & (POLLIN | POLLRDNORM | POLLRDBAND);
        if (write_ready)
          entry.revents |= entry.events & (POLLOUT | POLLWRNORM | POLLWRBAND);
        if (error)
          entry.revents |= POLLERR;
        if (hangup)
          entry.revents |= POLLHUP;
      }
      if (entry.revents)
        ++ready_count;
    }

    if (ready_count || no_wait)
      return ready_count;
    if (!infinite) {
      timespec now{};
      if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &now) != 0)
        return -1;
      if (isExpired(now, deadline))
        return 0;
    }
    const int result = yieldForPoll();
    if (result < 0)
      return fail(-result);
  }
}

} // namespace LIBC_NAMESPACE_DECL
