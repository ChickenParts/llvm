// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdint.h>
#include <sys/select.h>
#include <time.h>
#include <unistd.h>

extern int __llvm_libc_dos_exec_wait(const char *, const char *);

static int elapsed(const struct timespec *start,
                   const struct timespec *finish) {
  return finish->tv_sec > start->tv_sec ||
         (finish->tv_sec == start->tv_sec && finish->tv_nsec > start->tv_nsec);
}

int dos32_pipe_poll_probe(void) {
  int hold = open("PPHOLD.TMP", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0600);
  if (hold < 0)
    return 160;

  int hold_flags = fcntl(hold, F_GETFL);
  if ((hold_flags & O_ACCMODE) != O_RDWR ||
      fcntl(hold, F_SETFL, hold_flags) != 0 || fcntl(hold, F_GETFD) != 0 ||
      fcntl(hold, F_SETFD, FD_CLOEXEC) != 0 ||
      fcntl(hold, F_GETFD) != FD_CLOEXEC ||
      fcntl(hold, F_SETFD, 0) != 0 ||
      fcntl(hold, F_GETFD) != 0)
    return 159;
  errno = 0;
  if (fcntl(0x7fff, F_GETFD) != -1 || errno != EBADF)
    return 189;
  errno = 0;
  if (fcntl(hold, F_SETFD, FD_CLOEXEC | 2) != -1 || errno != EINVAL)
    return 190;

  int pipefd[2] = {-1, -1};
  if (pipe(pipefd) != 0 || pipefd[0] < 0 || pipefd[1] < 0 ||
      pipefd[0] == pipefd[1] || pipefd[0] == hold || pipefd[1] == hold)
    return 161;

  char arguments[] = " \"pipe handles\" 000 000 000";
  char *field = arguments + sizeof(" \"pipe handles\"");
  const int handles[] = {pipefd[0], pipefd[1], hold};
  for (unsigned i = 0; i < sizeof(handles) / sizeof(handles[0]); ++i) {
    const unsigned fd = handles[i];
    field[0] = '0' + fd / 100;
    field[1] = '0' + fd / 10 % 10;
    field[2] = '0' + fd % 10;
    field += 4;
  }
  if (__llvm_libc_dos_exec_wait("A:\\CHILD.EXE", arguments) != 37)
    return 191;

  if (fcntl(pipefd[0], F_GETFD) != 0 || fcntl(pipefd[1], F_GETFD) != 0 ||
      fcntl(pipefd[0], F_SETFD, FD_CLOEXEC) != 0 ||
      fcntl(pipefd[0], F_GETFD) != FD_CLOEXEC ||
      fcntl(pipefd[1], F_SETFD, FD_CLOEXEC) != 0 ||
      fcntl(pipefd[1], F_GETFD) != FD_CLOEXEC)
    return 162;
  if ((fcntl(pipefd[0], F_GETFL) & O_ACCMODE) != O_RDONLY ||
      (fcntl(pipefd[1], F_GETFL) & O_ACCMODE) != O_WRONLY)
    return 163;
  int read_flags = fcntl(pipefd[0], F_GETFL);
  int write_flags = fcntl(pipefd[1], F_GETFL);
  if (read_flags < 0 || write_flags < 0 ||
      fcntl(pipefd[0], F_SETFL, read_flags | O_NONBLOCK) != 0 ||
      fcntl(pipefd[1], F_SETFL, write_flags | O_NONBLOCK) != 0 ||
      !(fcntl(pipefd[0], F_GETFL) & O_NONBLOCK) ||
      !(fcntl(pipefd[1], F_GETFL) & O_NONBLOCK))
    return 164;

  char data[256];
  if (write(pipefd[0], "x", 1) != -1 || errno != EBADF ||
      read(pipefd[1], data, 1) != -1 || errno != EBADF)
    return 165;
  if (read(pipefd[0], data, 1) != -1 || errno != EAGAIN)
    return 166;

  struct pollfd events[2] = {{pipefd[0], POLLIN, -1}, {-1, POLLIN, -1}};
  if (poll(events, 2, 0) != 0 || events[0].revents != 0 ||
      events[1].revents != 0)
    return 167;
  struct timespec before, after;
  if (clock_gettime(CLOCK_MONOTONIC, &before) != 0 ||
      poll(events, 1, 10) != 0 || events[0].revents != 0 ||
      clock_gettime(CLOCK_MONOTONIC, &after) != 0 || !elapsed(&before, &after))
    return 168;

  if (write(pipefd[1], "abc", 3) != 3)
    return 169;
  events[0].fd = pipefd[0];
  events[0].events = POLLIN;
  events[0].revents = -1;
  events[1] = events[0];
  if (poll(events, 2, 0) != 2 || !(events[0].revents & POLLIN) ||
      !(events[1].revents & POLLIN))
    return 170;

  fd_set read_set;
  FD_ZERO(&read_set);
  FD_SET(pipefd[0], &read_set);
  struct timeval zero = {0, 0};
  if (select(pipefd[0] + 1, &read_set, 0, 0, &zero) != 1 ||
      !FD_ISSET(pipefd[0], &read_set))
    return 171;
  if (read(pipefd[0], data, sizeof(data)) != 3 || data[0] != 'a' ||
      data[1] != 'b' || data[2] != 'c')
    return 172;

  int reader_copy = dup(pipefd[0]);
  if (reader_copy < 0 || fcntl(reader_copy, F_GETFD) != 0 ||
      !(fcntl(reader_copy, F_GETFL) & O_NONBLOCK) ||
      fcntl(reader_copy, F_SETFD, FD_CLOEXEC) != 0 ||
      fcntl(reader_copy, F_GETFD) != FD_CLOEXEC ||
      fcntl(pipefd[0], F_GETFD) != FD_CLOEXEC)
    return 173;
  read_flags = fcntl(reader_copy, F_GETFL);
  if (fcntl(reader_copy, F_SETFL, read_flags & ~O_NONBLOCK) != 0 ||
      (fcntl(pipefd[0], F_GETFL) & O_NONBLOCK) ||
      fcntl(pipefd[0], F_SETFL, read_flags) != 0)
    return 174;

  unsigned filled = 0;
  int full = 0;
  for (unsigned attempt = 0; attempt < 4096; ++attempt) {
    ssize_t written = write(pipefd[1], data, sizeof(data));
    if (written < 0) {
      if (errno == EAGAIN)
        full = 1;
      else
        return 175;
      break;
    }
    if (written == 0 || written > (ssize_t)sizeof(data))
      return 176;
    filled += (unsigned)written;
  }
  if (!full || filled == 0)
    return 177;
  events[0].fd = pipefd[1];
  events[0].events = POLLOUT;
  events[0].revents = -1;
  if (poll(events, 1, 0) != 0 || events[0].revents != 0)
    return 178;
  if (read(pipefd[0], data, 1) != 1 || poll(events, 1, 0) != 1 ||
      !(events[0].revents & POLLOUT))
    return 179;

  if (fcntl(pipefd[1], F_SETFD, FD_CLOEXEC) != 0 ||
      dup2(pipefd[1], hold) != hold || fcntl(hold, F_GETFD) != 0 ||
      !(fcntl(hold, F_GETFL) & O_NONBLOCK) || write(hold, "!", 1) != 1)
    return 180;
  if (close(pipefd[1]) != 0 || close(hold) != 0)
    return 181;

  events[0].fd = pipefd[0];
  events[0].events = POLLIN;
  events[0].revents = 0;
  events[1].fd = reader_copy;
  events[1].events = POLLIN;
  events[1].revents = 0;
  if (poll(events, 2, 0) != 2 ||
      (events[0].revents & (POLLIN | POLLHUP)) != (POLLIN | POLLHUP) ||
      (events[1].revents & (POLLIN | POLLHUP)) != (POLLIN | POLLHUP))
    return 182;

  unsigned drained = 0;
  for (unsigned attempt = 0; attempt < 4096; ++attempt) {
    ssize_t count = read(pipefd[0], data, sizeof(data));
    if (count < 0)
      return 183;
    if (count == 0)
      break;
    drained += (unsigned)count;
  }
  if (drained != filled || read(reader_copy, data, 1) != 0)
    return 184;

  if (close(pipefd[0]) != 0)
    return 185;
  events[0].fd = pipefd[0];
  events[0].events = POLLIN;
  events[0].revents = 0;
  if (poll(events, 1, 0) != 1 || events[0].revents != POLLNVAL ||
      close(reader_copy) != 0)
    return 186;

  int error_pipe[2];
  if (pipe(error_pipe) != 0 || close(error_pipe[0]) != 0)
    return 187;
  events[0].fd = error_pipe[1];
  events[0].events = POLLOUT;
  events[0].revents = 0;
  if (poll(events, 1, 0) != 1 || !(events[0].revents & POLLERR) ||
      close(error_pipe[1]) != 0 || unlink("PPHOLD.TMP") != 0)
    return 188;

  return 0;
}
