// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "io.h"

#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/fcntl-macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/stdlib/free.h"
#include "src/stdlib/malloc.h"
#include "src/unistd/close.h"
#include "src/unistd/pipe.h"

namespace LIBC_NAMESPACE_DECL {
namespace dos {
namespace {

constexpr size_t PIPE_CAPACITY = 4096;
constexpr size_t MAX_PIPES = 128;

struct PipeState {
  unsigned char *buffer;
  size_t read_offset;
  size_t write_offset;
  size_t size;
  unsigned readers;
  unsigned writers;
  bool read_nonblocking;
  bool write_nonblocking;
  bool used;
};

struct PipeDescriptor {
  uint8_t pipe_index_plus_one;
  bool is_read_end;
  uint32_t generation;
};

PipeState Pipes[MAX_PIPES] = {};
PipeDescriptor Descriptors[DOS_MAX_TRACKED_HANDLES] = {};

PipeState *pipeFor(int fd) {
  if (static_cast<unsigned>(fd) >= DOS_MAX_TRACKED_HANDLES)
    return nullptr;
  const auto entry = Descriptors[fd].pipe_index_plus_one;
  if (!entry)
    return nullptr;
  auto &pipe = Pipes[entry - 1];
  return pipe.used ? &pipe : nullptr;
}

bool isReadEnd(int fd) {
  return static_cast<unsigned>(fd) < DOS_MAX_TRACKED_HANDLES &&
         Descriptors[fd].is_read_end;
}

void destroyIfUnused(PipeState &pipe) {
  if (pipe.readers || pipe.writers)
    return;
  LIBC_NAMESPACE::free(pipe.buffer);
  pipe = {};
}

void assignDescriptor(int fd, uint8_t pipe_index_plus_one, bool is_read_end) {
  auto &descriptor = Descriptors[fd];
  descriptor.pipe_index_plus_one = pipe_index_plus_one;
  descriptor.is_read_end = is_read_end;
  ++descriptor.generation;
}

void releaseDescriptor(int fd) {
  if (static_cast<unsigned>(fd) >= DOS_MAX_TRACKED_HANDLES)
    return;
  const auto entry = Descriptors[fd].pipe_index_plus_one;
  if (!entry)
    return;
  auto &pipe = Pipes[entry - 1];
  const bool read_end = Descriptors[fd].is_read_end;
  assignDescriptor(fd, 0, false);
  if (pipe.used) {
    if (read_end) {
      if (pipe.readers)
        --pipe.readers;
    } else if (pipe.writers) {
      --pipe.writers;
    }
    destroyIfUnused(pipe);
  }
}

} // namespace

int createPipe(int pipefd[2]) {
  if (!pipefd)
    return -EFAULT;

  unsigned slot = MAX_PIPES;
  for (unsigned i = 0; i < MAX_PIPES; ++i) {
    if (!Pipes[i].used) {
      slot = i;
      break;
    }
  }
  if (slot == MAX_PIPES)
    return -EMFILE;

  auto *buffer =
      static_cast<unsigned char *>(LIBC_NAMESPACE::malloc(PIPE_CAPACITY));
  if (!buffer)
    return -ENOMEM;

  const int read_fd = openPipeReservation(O_RDONLY);
  if (read_fd < 0) {
    LIBC_NAMESPACE::free(buffer);
    return read_fd;
  }
  const int write_fd = openPipeReservation(O_WRONLY);
  if (write_fd < 0) {
    LIBC_NAMESPACE::close(read_fd);
    LIBC_NAMESPACE::free(buffer);
    return write_fd;
  }

  if (static_cast<unsigned>(read_fd) >= DOS_MAX_TRACKED_HANDLES ||
      static_cast<unsigned>(write_fd) >= DOS_MAX_TRACKED_HANDLES) {
    LIBC_NAMESPACE::close(write_fd);
    LIBC_NAMESPACE::close(read_fd);
    LIBC_NAMESPACE::free(buffer);
    return -EMFILE;
  }

  Pipes[slot] = {buffer, 0, 0, 0, 1, 1, false, false, true};
  const auto pipe_index = static_cast<uint8_t>(slot + 1);
  assignDescriptor(read_fd, pipe_index, true);
  assignDescriptor(write_fd, pipe_index, false);
  pipefd[0] = read_fd;
  pipefd[1] = write_fd;
  return 0;
}

bool isPipeDescriptor(int fd) { return pipeFor(fd) != nullptr; }

void closePipeDescriptor(int fd) { releaseDescriptor(fd); }

void duplicatePipeDescriptor(int oldfd, int newfd) {
  if (oldfd == newfd || static_cast<unsigned>(newfd) >= DOS_MAX_TRACKED_HANDLES)
    return;
  const auto source = static_cast<unsigned>(oldfd) < DOS_MAX_TRACKED_HANDLES
                          ? Descriptors[oldfd]
                          : PipeDescriptor{};
  releaseDescriptor(newfd);
  if (!source.pipe_index_plus_one)
    return;
  auto &pipe = Pipes[source.pipe_index_plus_one - 1];
  if (!pipe.used)
    return;
  assignDescriptor(newfd, source.pipe_index_plus_one, source.is_read_end);
  if (source.is_read_end)
    ++pipe.readers;
  else
    ++pipe.writers;
}

int getPipeStatusFlags(int fd, int &flags) {
  auto *pipe = pipeFor(fd);
  if (!pipe)
    return 0;
  flags = isReadEnd(fd) ? O_RDONLY | O_BINARY : O_WRONLY | O_BINARY;
  if (isReadEnd(fd) ? pipe->read_nonblocking : pipe->write_nonblocking)
    flags |= O_NONBLOCK;
  return 1;
}

int setPipeStatusFlags(int fd, int flags) {
  auto *pipe = pipeFor(fd);
  if (!pipe)
    return 0;
  const int access = isReadEnd(fd) ? O_RDONLY : O_WRONLY;
  if ((flags & O_ACCMODE) != access || (flags & O_BINARY) == 0 ||
      (flags & ~(O_ACCMODE | O_BINARY | O_NONBLOCK)) != 0)
    return -EINVAL;
  if (isReadEnd(fd))
    pipe->read_nonblocking = (flags & O_NONBLOCK) != 0;
  else
    pipe->write_nonblocking = (flags & O_NONBLOCK) != 0;
  return 1;
}

int queryPipeReadiness(int fd, bool want_read, bool want_write,
                       bool &read_ready, bool &write_ready, bool &hangup,
                       bool &error) {
  read_ready = false;
  write_ready = false;
  hangup = false;
  error = false;
  auto *pipe = pipeFor(fd);
  if (!pipe)
    return 0;

  if (isReadEnd(fd)) {
    read_ready = want_read && (pipe->size != 0 || pipe->writers == 0);
    hangup = pipe->writers == 0;
  } else {
    write_ready =
        want_write && pipe->size < PIPE_CAPACITY && pipe->readers != 0;
    error = pipe->readers == 0;
  }
  return 1;
}

ssize_t readPipe(int fd, void *buffer, size_t count) {
  auto *pipe = pipeFor(fd);
  if (!pipe || !isReadEnd(fd))
    return -EBADF;
  if (!count)
    return 0;
  const uint32_t generation = Descriptors[fd].generation;

  for (;;) {
    if (pipe->size) {
      const size_t amount = count < pipe->size ? count : pipe->size;
      auto *bytes = static_cast<unsigned char *>(buffer);
      for (size_t i = 0; i < amount; ++i) {
        bytes[i] = pipe->buffer[pipe->read_offset];
        pipe->read_offset = (pipe->read_offset + 1) % PIPE_CAPACITY;
      }
      pipe->size -= amount;
      return amount;
    }
    if (!pipe->writers)
      return 0;
    if (pipe->read_nonblocking)
      return -EAGAIN;
    if (const int error = waitForIOProgress())
      return -error;
    // The scheduler can close and reuse both the descriptor and pipe slot.
    if (Descriptors[fd].generation != generation)
      return -EBADF;
  }
}

ssize_t writePipe(int fd, const void *buffer, size_t count) {
  auto *pipe = pipeFor(fd);
  if (!pipe || isReadEnd(fd))
    return -EBADF;
  if (!count)
    return 0;
  const uint32_t generation = Descriptors[fd].generation;

  const auto *bytes = static_cast<const unsigned char *>(buffer);
  for (;;) {
    if (!pipe->readers)
      return -EPIPE;
    const size_t available = PIPE_CAPACITY - pipe->size;
    if (available && (count > PIPE_CAPACITY || available >= count)) {
      const size_t amount = count < available ? count : available;
      for (size_t i = 0; i < amount; ++i) {
        pipe->buffer[pipe->write_offset] = bytes[i];
        pipe->write_offset = (pipe->write_offset + 1) % PIPE_CAPACITY;
      }
      pipe->size += amount;
      return amount;
    }
    if (pipe->write_nonblocking)
      return -EAGAIN;
    if (const int error = waitForIOProgress())
      return -error;
    // The scheduler can close and reuse both the descriptor and pipe slot.
    if (Descriptors[fd].generation != generation)
      return -EBADF;
  }
}

} // namespace dos

LLVM_LIBC_FUNCTION(int, pipe, (int pipefd[2])) {
  const int result = dos::createPipe(pipefd);
  if (result < 0) {
    libc_errno = -result;
    return -1;
  }
  return 0;
}

} // namespace LIBC_NAMESPACE_DECL
