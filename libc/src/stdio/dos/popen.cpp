// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "hdr/errno_macros.h"
#include "hdr/fcntl_macros.h"
#include "hdr/stdio_macros.h"
#include "hdr/types/FILE.h"
#include "hdr/unistd_macros.h"
#include "include/llvm-libc-macros/dos/fcntl-macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"
#include "src/__support/threads/mutex.h"
#include "src/fcntl/open.h"
#include "src/stdio/fclose.h"
#include "src/stdio/fdopen.h"
#include "src/stdio/fflush.h"
#include "src/stdio/popen.h"
#include "src/stdio/snprintf.h"
#include "src/stdlib/free.h"
#include "src/stdlib/getenv.h"
#include "src/stdlib/malloc.h"
#include "src/stdlib/system.h"
#include "src/string/strlen.h"
#include "src/unistd/close.h"
#include "src/unistd/dup.h"
#include "src/unistd/dup2.h"
#include "src/unistd/getpid.h"
#include "src/unistd/lseek.h"
#include "src/unistd/unlink.h"

namespace LIBC_NAMESPACE_DECL {
namespace {

constexpr size_t TEMP_PATH_SIZE = 260;
constexpr unsigned TEMP_NAME_COUNT = 1u << 12;

struct PopenState {
  ::FILE *stream;
  int descriptor;
  bool read_mode;
  int status;
  char path[TEMP_PATH_SIZE];
  char *command;
  PopenState *next;
};

PopenState *OpenPopenStreams = nullptr;
Mutex PopenStateLock(/*timed=*/false, /*recursive=*/false, /*robust=*/false,
                     /*pshared=*/false);
unsigned NextTempName = 0;

int copyString(const char *source, char *destination, size_t size) {
  size_t length = 0;
  while (source[length]) {
    if (length == size - 1)
      return -1;
    destination[length] = source[length];
    ++length;
  }
  destination[length] = '\0';
  return 0;
}

int createSpoolFile(char *path, size_t path_size, bool text_mode) {
  const char *directories[] = {LIBC_NAMESPACE::getenv("TMP"),
                               LIBC_NAMESPACE::getenv("TEMP"), "."};
  const unsigned process_id =
      static_cast<unsigned>(LIBC_NAMESPACE::getpid()) & 0xffff;
  int last_error = ENOENT;

  for (const char *directory : directories) {
    if (!directory || !directory[0])
      continue;
    const size_t directory_length = LIBC_NAMESPACE::strlen(directory);
    const bool has_separator = directory_length &&
                               (directory[directory_length - 1] == '/' ||
                                directory[directory_length - 1] == '\\');
    const char *separator = has_separator ? "" : "\\";

    for (unsigned attempt = 0; attempt != TEMP_NAME_COUNT; ++attempt) {
      const unsigned suffix =
          __atomic_fetch_add(&NextTempName, 1u, __ATOMIC_RELAXED) &
          (TEMP_NAME_COUNT - 1);
      const int length = LIBC_NAMESPACE::snprintf(
          path, path_size, "%s%sR%04X%03X.TMP", directory, separator,
          process_id, suffix);
      if (length < 0 || static_cast<size_t>(length) >= path_size) {
        last_error = ENAMETOOLONG;
        break;
      }

      const int descriptor = LIBC_NAMESPACE::open(
          path, O_RDWR | O_CREAT | O_EXCL |
                    (text_mode ? O_TEXT : O_BINARY),
          0600);
      if (descriptor >= 0)
        return descriptor;
      last_error = libc_errno;
      if (last_error != EEXIST)
        break;
    }
  }

  libc_errno = last_error;
  return -1;
}

int runWithRedirect(const char *command, int spool_descriptor,
                    int standard_descriptor, int &status) {
  PopenStateLock.lock();
  if (LIBC_NAMESPACE::fflush(nullptr) != 0) {
    PopenStateLock.unlock();
    return -1;
  }

  // This DOS dup2 implementation requires an open destination descriptor.
  // Refuse a closed standard stream before changing any handles.
  const int saved_descriptor = LIBC_NAMESPACE::dup(standard_descriptor);
  if (saved_descriptor < 0) {
    PopenStateLock.unlock();
    return -1;
  }

  if (LIBC_NAMESPACE::dup2(spool_descriptor, standard_descriptor) < 0) {
    int error = libc_errno;
    if (LIBC_NAMESPACE::dup2(saved_descriptor, standard_descriptor) < 0)
      error = libc_errno;
    if (LIBC_NAMESPACE::close(saved_descriptor) < 0 && error == 0)
      error = libc_errno;
    PopenStateLock.unlock();
    libc_errno = error;
    return -1;
  }

  const int command_status = LIBC_NAMESPACE::system(command);
  const int command_error = command_status < 0 ? libc_errno : 0;

  int restore_error = 0;
  if (LIBC_NAMESPACE::dup2(saved_descriptor, standard_descriptor) < 0)
    restore_error = libc_errno;
  if (LIBC_NAMESPACE::close(saved_descriptor) < 0 && restore_error == 0)
    restore_error = libc_errno;
  PopenStateLock.unlock();
  if (restore_error) {
    libc_errno = restore_error;
    return -1;
  }
  if (command_status < 0) {
    libc_errno = command_error;
    return -1;
  }

  status = command_status;
  return 0;
}

int disposeState(PopenState *state) {
  int cleanup_error = 0;
  if (state->stream) {
    if (LIBC_NAMESPACE::fclose(state->stream) != 0)
      cleanup_error = libc_errno;
  } else if (state->descriptor >= 0 &&
             LIBC_NAMESPACE::close(state->descriptor) < 0) {
    cleanup_error = libc_errno;
  }

  if (LIBC_NAMESPACE::unlink(state->path) < 0 && libc_errno != ENOENT &&
      cleanup_error == 0)
    cleanup_error = libc_errno;

  LIBC_NAMESPACE::free(state->command);
  LIBC_NAMESPACE::free(state);
  if (cleanup_error) {
    libc_errno = cleanup_error;
    return -1;
  }
  return 0;
}

void insertState(PopenState *state) {
  PopenStateLock.lock();
  state->next = OpenPopenStreams;
  OpenPopenStreams = state;
  PopenStateLock.unlock();
}

PopenState *removeState(::FILE *stream) {
  PopenStateLock.lock();
  PopenState **link = &OpenPopenStreams;
  while (*link && (*link)->stream != stream)
    link = &(*link)->next;
  PopenState *state = *link;
  if (state)
    *link = state->next;
  PopenStateLock.unlock();
  return state;
}

} // namespace

LLVM_LIBC_FUNCTION(::FILE *, popen, (const char *command, const char *mode)) {
  if (!command || !mode || (mode[0] != 'r' && mode[0] != 'w')) {
    libc_errno = EINVAL;
    return nullptr;
  }
  const bool read_mode = mode[0] == 'r';
  bool text_mode = false;
  if (mode[1] == 'b' && mode[2] == '\0') {
    text_mode = false;
  } else if (mode[1] == 't' && mode[2] == '\0') {
    text_mode = true;
  } else if (mode[1] != '\0') {
    libc_errno = EINVAL;
    return nullptr;
  }

  const size_t command_length = LIBC_NAMESPACE::strlen(command);
  if (command_length == static_cast<size_t>(-1)) {
    libc_errno = E2BIG;
    return nullptr;
  }
  char *command_copy =
      static_cast<char *>(LIBC_NAMESPACE::malloc(command_length + 1));
  if (!command_copy) {
    libc_errno = ENOMEM;
    return nullptr;
  }
  if (copyString(command, command_copy, command_length + 1) < 0) {
    LIBC_NAMESPACE::free(command_copy);
    libc_errno = E2BIG;
    return nullptr;
  }

  auto *state = static_cast<PopenState *>(
      LIBC_NAMESPACE::malloc(sizeof(PopenState)));
  if (!state) {
    LIBC_NAMESPACE::free(command_copy);
    libc_errno = ENOMEM;
    return nullptr;
  }
  state->stream = nullptr;
  state->descriptor = -1;
  state->read_mode = read_mode;
  state->status = -1;
  state->command = command_copy;
  state->next = nullptr;

  const int descriptor =
      createSpoolFile(state->path, sizeof(state->path), text_mode);
  if (descriptor < 0) {
    const int error = libc_errno;
    LIBC_NAMESPACE::free(state->command);
    LIBC_NAMESPACE::free(state);
    libc_errno = error;
    return nullptr;
  }
  state->descriptor = descriptor;

  const char *stream_mode = state->read_mode
                                ? (text_mode ? "r" : "rb")
                                : (text_mode ? "w" : "wb");
  state->stream = LIBC_NAMESPACE::fdopen(descriptor, stream_mode);
  if (!state->stream) {
    const int error = libc_errno;
    if (disposeState(state) == 0)
      libc_errno = error;
    return nullptr;
  }

  if (state->read_mode) {
    if (runWithRedirect(command_copy, descriptor, 1, state->status) < 0) {
      const int error = libc_errno;
      if (disposeState(state) < 0)
        return nullptr;
      libc_errno = error;
      return nullptr;
    }
    if (LIBC_NAMESPACE::lseek(descriptor, 0, SEEK_SET) < 0) {
      const int error = libc_errno;
      if (disposeState(state) < 0)
        return nullptr;
      libc_errno = error;
      return nullptr;
    }
  }

  insertState(state);
  return state->stream;
}

LLVM_LIBC_FUNCTION(int, pclose, (::FILE *stream)) {
  PopenState *state = stream ? removeState(stream) : nullptr;
  if (!state) {
    libc_errno = EINVAL;
    return -1;
  }

  int status = state->status;
  int operation_error = 0;
  if (!state->read_mode) {
    if (LIBC_NAMESPACE::fflush(stream) != 0) {
      operation_error = libc_errno;
    } else if (LIBC_NAMESPACE::lseek(state->descriptor, 0, SEEK_SET) < 0) {
      operation_error = libc_errno;
    } else if (runWithRedirect(state->command, state->descriptor, 0, status) <
               0) {
      operation_error = libc_errno;
    }
  }

  if (disposeState(state) < 0 && operation_error == 0)
    operation_error = libc_errno;
  if (operation_error) {
    libc_errno = operation_error;
    return -1;
  }
  return status;
}

} // namespace LIBC_NAMESPACE_DECL
