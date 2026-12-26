// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "src/__support/File/dos/file.h"

#include "hdr/errno_macros.h"
#include "hdr/fcntl_macros.h"
#include "hdr/stdio_macros.h"
#include "hdr/types/FILE.h"
#include "hdr/types/ssize_t.h"
#include "src/__support/CPP/new.h"
#include "src/__support/File/file_impl.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/alloc-checker.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/fcntl/open.h"
#include "src/stdio/stderr.h"
#include "src/stdio/stdin.h"
#include "src/stdio/stdout.h"
#include "src/unistd/close.h"
#include "src/unistd/dup2.h"
#include "src/unistd/lseek.h"
#include "src/unistd/read.h"
#include "src/unistd/write.h"

#include "include/llvm-libc-macros/dos/fcntl-macros.h"

namespace LIBC_NAMESPACE_DECL {

struct __llvm_libc_stdio_cookie {
  unsigned handle;
};

extern "C" ssize_t __llvm_libc_stdio_read(void *cookie, char *buffer,
                                          size_t size);
extern "C" ssize_t __llvm_libc_stdio_write(void *cookie, const char *buffer,
                                           size_t size);

static DOSFile stdin_file(0, nullptr, 0, _IONBF, false, FileMode::READ_MODE,
                          false, true, false);
static DOSFile stdout_file(1, nullptr, 0, _IOLBF, false, FileMode::WRITE_MODE,
                           false, true, false);
static DOSFile stderr_file(2, nullptr, 0, _IONBF, false, FileMode::WRITE_MODE,
                           false, true, false);

LLVM_LIBC_VARIABLE(FILE *, stdin) = reinterpret_cast<FILE *>(&stdin_file);
LLVM_LIBC_VARIABLE(FILE *, stdout) = reinterpret_cast<FILE *>(&stdout_file);
LLVM_LIBC_VARIABLE(FILE *, stderr) = reinterpret_cast<FILE *>(&stderr_file);

FileIOResult FilePlatform::write(File *f, const void *data, size_t size) {
  auto *dos_file = reinterpret_cast<DOSFile *>(f);
  if (dos_file->is_standard_stream() && dos_file->get_fd() != 0) {
    __llvm_libc_stdio_cookie cookie{static_cast<unsigned>(dos_file->get_fd())};
    ssize_t result =
        __llvm_libc_stdio_write(&cookie, static_cast<const char *>(data), size);
    if (result < 0)
      return {0, static_cast<int>(-result)};
    return static_cast<size_t>(result);
  }

  if (dos_file->is_append() &&
      LIBC_NAMESPACE::lseek(dos_file->get_fd(), 0, SEEK_END) < 0)
    return {0, libc_errno};

  ssize_t result =
      LIBC_NAMESPACE::write(dos_file->get_fd(), const_cast<void *>(data), size);
  if (result < 0)
    return {0, libc_errno};
  return static_cast<size_t>(result);
}

FileIOResult FilePlatform::read(File *f, void *buffer, size_t size) {
  auto *dos_file = reinterpret_cast<DOSFile *>(f);
  if (dos_file->is_standard_stream()) {
    __llvm_libc_stdio_cookie cookie{static_cast<unsigned>(dos_file->get_fd())};
    ssize_t result =
        __llvm_libc_stdio_read(&cookie, static_cast<char *>(buffer), size);
    if (result < 0)
      return {0, static_cast<int>(-result)};
    return static_cast<size_t>(result);
  }

  ssize_t result = LIBC_NAMESPACE::read(dos_file->get_fd(), buffer, size);
  if (result < 0)
    return {0, libc_errno};
  return static_cast<size_t>(result);
}

ErrorOr<off_t> FilePlatform::seek(File *f, off_t offset, int whence) {
  auto *dos_file = reinterpret_cast<DOSFile *>(f);
  off_t result = LIBC_NAMESPACE::lseek(dos_file->get_fd(), offset, whence);
  if (result < 0)
    return Error(libc_errno);
  return result;
}

int FilePlatform::close_handle(File *f) {
  auto *dos_file = static_cast<DOSFile *>(f);
  if (!dos_file->owns_descriptor() || dos_file->fd < 0)
    return 0;
  int result = LIBC_NAMESPACE::close(dos_file->fd);
  dos_file->fd = -1;
  return result < 0 ? libc_errno : 0;
}

void FilePlatform::destroy(File *f) { delete static_cast<DOSFile *>(f); }

template class FileImpl<FilePlatform>;

ErrorOr<File *> create_file_from_fd(int fd, const char *mode) {
  if (fd < 0)
    return Error(EBADF);

  const FileMode file_mode(mode);
  if (!file_mode.is_valid())
    return Error(EINVAL);

  uint8_t *buffer;
  {
    AllocChecker checker;
    buffer = new (checker) uint8_t[File::DEFAULT_BUFFER_SIZE];
    if (!checker)
      return Error(ENOMEM);
  }

  AllocChecker checker;
  auto *file =
      new (checker) DOSFile(fd, buffer, File::DEFAULT_BUFFER_SIZE, _IOFBF, true,
                            file_mode, true, false, file_mode.is_append());
  if (!checker) {
    delete[] buffer;
    return Error(ENOMEM);
  }

  File::add_file(file);
  if (file_mode.is_append()) {
    auto seek_result = file->seek(0, SEEK_END);
    if (!seek_result.has_value()) {
      int error = seek_result.error();
      File::remove_file(file);
      delete[] buffer;
      delete file;
      return Error(error);
    }
  }
  return static_cast<File *>(file);
}

ErrorOr<File *> openfile(const char *path, const char *mode) {
  const FileMode file_mode(mode);
  if (!file_mode.is_valid())
    return Error(EINVAL);

  int flags = file_mode.is_update() ? O_RDWR
              : file_mode.is_read() ? O_RDONLY
                                    : O_WRONLY;
  if (file_mode.is_write())
    flags |= O_CREAT | O_TRUNC;
  if (file_mode.is_append())
    flags |= O_CREAT;
  if (file_mode.is_exclusive_create())
    flags |= O_CREAT | O_EXCL;

  const int fd = LIBC_NAMESPACE::open(path, flags, 0666);
  if (fd < 0)
    return Error(libc_errno);

  auto result = create_file_from_fd(fd, mode);
  if (!result.has_value()) {
    int error = result.error();
    LIBC_NAMESPACE::close(fd);
    return Error(error);
  }
  return result.value();
}

ErrorOr<int> get_fileno(File *f) {
  int fd = static_cast<DOSFile *>(f)->get_fd();
  if (fd < 0)
    return Error(EBADF);
  return fd;
}

int DOSFile::reopen_unlocked(const char *path, const char *mode) {
  flush_unlocked();
  const FileMode new_mode(mode);
  if (!path) {
    if (!new_mode.is_valid())
      return EINVAL;
    int flags = 0;
    int result = dos::getHandleStatusFlags(fd, flags);
    if (result < 0)
      return -result;
    if (((flags & O_ACCMODE) == O_RDONLY && new_mode.write_allowed()) ||
        ((flags & O_ACCMODE) == O_WRONLY && new_mode.read_allowed()))
      return EBADF;
    if ((flags & O_APPEND) && !new_mode.is_append())
      return ENOTSUP;
    append = new_mode.is_append();
    reset_stream_state_unlocked(new_mode);
    return 0;
  }

  int old_fd = fd;
  int error = 0;
  int new_fd = -1;
  if (!new_mode.is_valid()) {
    error = EINVAL;
  } else {
    int flags = new_mode.is_update() ? O_RDWR
                : new_mode.is_read() ? O_RDONLY
                                     : O_WRONLY;
    if (new_mode.is_write())
      flags |= O_CREAT | O_TRUNC;
    if (new_mode.is_append())
      flags |= O_CREAT | O_APPEND;
    if (new_mode.is_exclusive_create())
      flags |= O_CREAT | O_EXCL;
    new_fd = LIBC_NAMESPACE::open(path, flags, 0666);
    if (new_fd < 0)
      error = libc_errno;
  }
  if (error) {
    if (old_fd >= 0)
      LIBC_NAMESPACE::close(old_fd);
    fd = -1;
  } else if (old_fd >= 0) {
    if (LIBC_NAMESPACE::dup2(new_fd, old_fd) < 0) {
      error = libc_errno;
      LIBC_NAMESPACE::close(new_fd);
      LIBC_NAMESPACE::close(old_fd);
      fd = -1;
    } else {
      LIBC_NAMESPACE::close(new_fd);
      fd = old_fd;
    }
  } else {
    fd = new_fd;
  }
  owns_fd = true;
  standard_stream = false;
  append = new_mode.is_append();
  reset_stream_state_unlocked(new_mode);
  return error;
}

int reopenfile_unlocked(File *f, const char *path, const char *mode) {
  return reinterpret_cast<DOSFile *>(f)->reopen_unlocked(path, mode);
}

int reopenfile(File *f, const char *path, const char *mode) {
  File::FileLock lock(f);
  return reopenfile_unlocked(f, path, mode);
}

} // namespace LIBC_NAMESPACE_DECL
