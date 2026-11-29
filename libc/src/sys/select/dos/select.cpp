//===-- DOS32 implementation of select ------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/sys/select/select.h"

#include "hdr/errno_macros.h"
#include "hdr/time_macros.h"
#include "hdr/types/struct_timespec.h"
#include "include/llvm-libc-macros/sys-select-macros.h"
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

void updateRemainingTimeout(const timespec &now, const timespec &deadline,
                            timeval &timeout) {
  if (isExpired(now, deadline)) {
    timeout.tv_sec = 0;
    timeout.tv_usec = 0;
    return;
  }

  auto seconds = deadline.tv_sec - now.tv_sec;
  long nanoseconds = deadline.tv_nsec - now.tv_nsec;
  if (nanoseconds < 0) {
    --seconds;
    nanoseconds += NANOSECONDS_PER_SECOND;
  }
  timeout.tv_sec = seconds;
  timeout.tv_usec = nanoseconds / 1000;
}

void addTimeout(const timeval &timeout, timespec &deadline) {
  using TimeType = decltype(deadline.tv_sec);
  constexpr TimeType MAX_TIME = cpp::numeric_limits<TimeType>::max();

  if (timeout.tv_sec > MAX_TIME - deadline.tv_sec) {
    deadline.tv_sec = MAX_TIME;
    deadline.tv_nsec = NANOSECONDS_PER_SECOND - 1;
    return;
  }

  deadline.tv_sec += timeout.tv_sec;
  const long nanoseconds =
      deadline.tv_nsec + static_cast<long>(timeout.tv_usec) * 1000;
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

} // namespace

LLVM_LIBC_FUNCTION(int, select,
                   (int nfds, fd_set *__restrict read_set,
                    fd_set *__restrict write_set, fd_set *__restrict error_set,
                    struct timeval *__restrict timeout)) {
  if (nfds < 0 || nfds > FD_SETSIZE)
    return fail(EINVAL);
  if (timeout && (timeout->tv_sec < 0 || timeout->tv_usec < 0 ||
                  timeout->tv_usec >= 1000000))
    return fail(EINVAL);

  fd_set requested_read{};
  fd_set requested_write{};
  fd_set requested_error{};
  if (read_set)
    requested_read = *read_set;
  if (write_set)
    requested_write = *write_set;
  if (error_set)
    requested_error = *error_set;

  // DOS has no exceptional-readiness interface. Validate every requested
  // handle before reporting that limitation, and leave every input set
  // untouched.
  bool has_error_descriptor = false;
  if (error_set)
    for (int fd = 0; fd < nfds; ++fd)
      has_error_descriptor |= FD_ISSET(fd, &requested_error);
  if (has_error_descriptor) {
    for (int fd = 0; fd < nfds; ++fd) {
      const bool requested = (read_set && FD_ISSET(fd, &requested_read)) ||
                             (write_set && FD_ISSET(fd, &requested_write)) ||
                             (error_set && FD_ISSET(fd, &requested_error));
      if (!requested)
        continue;

      bool read_ready = false;
      bool write_ready = false;
      const int result =
          dos::queryHandleReadiness(fd, false, false, read_ready, write_ready);
      if (result < 0)
        return fail(-result);
    }
    return fail(ENOTSUP);
  }

  const bool no_wait = timeout && timeout->tv_sec == 0 && timeout->tv_usec == 0;
  timespec deadline{};
  if (timeout && !no_wait) {
    if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &deadline) != 0)
      return -1;
    addTimeout(*timeout, deadline);
  }

  for (;;) {
    fd_set ready_read{};
    fd_set ready_write{};
    fd_set ready_error{};
    FD_ZERO(&ready_read);
    FD_ZERO(&ready_write);
    FD_ZERO(&ready_error);
    int ready_count = 0;

    for (int fd = 0; fd < nfds; ++fd) {
      const bool want_read = read_set && FD_ISSET(fd, &requested_read);
      const bool want_write = write_set && FD_ISSET(fd, &requested_write);
      if (!want_read && !want_write)
        continue;

      bool read_ready = false;
      bool write_ready = false;
      const int result = dos::queryHandleReadiness(fd, want_read, want_write,
                                                   read_ready, write_ready);
      if (result < 0)
        return fail(-result);

      if (want_read && read_ready) {
        FD_SET(fd, &ready_read);
        ++ready_count;
      }
      if (want_write && write_ready) {
        FD_SET(fd, &ready_write);
        ++ready_count;
      }
    }

    if (ready_count || no_wait) {
      if (timeout && !no_wait) {
        timespec now{};
        if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &now) != 0)
          return -1;
        updateRemainingTimeout(now, deadline, *timeout);
      }
      if (read_set)
        *read_set = ready_read;
      if (write_set)
        *write_set = ready_write;
      if (error_set)
        *error_set = ready_error;
      return ready_count;
    }

    if (timeout) {
      timespec now{};
      if (LIBC_NAMESPACE::clock_gettime(CLOCK_MONOTONIC, &now) != 0)
        return -1;
      if (isExpired(now, deadline)) {
        updateRemainingTimeout(now, deadline, *timeout);
        if (read_set)
          *read_set = ready_read;
        if (write_set)
          *write_set = ready_write;
        if (error_set)
          *error_set = ready_error;
        return 0;
      }
    }
    if (const int error = dos::waitForIOProgress())
      return fail(error);
  }
}

} // namespace LIBC_NAMESPACE_DECL
