//===-- DOS implementation of <dirent.h> entrypoints ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/sys-stat-macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"
#include "src/dirent/closedir.h"
#include "src/dirent/opendir.h"
#include "src/dirent/readdir.h"
#include "src/dirent/rewinddir.h"
#include "src/dirent/seekdir.h"
#include "src/dirent/telldir.h"
#include "src/stdlib/free.h"
#include "src/stdlib/malloc.h"
#include "src/sys/stat/stat.h"
#include "src/unistd/getcwd.h"

#include <dirent.h>
#include <limits.h>
#include <stddef.h>
#include <string.h>

namespace {

constexpr size_t PATH_CAPACITY = LIBC_NAMESPACE::dos::DOS_LFN_FIND_NAME_SIZE;
constexpr size_t SEARCH_STATE_SIZE =
    LIBC_NAMESPACE::dos::DOS_LFN_FIND_STATE_SIZE;

struct DOSDirectory {
  char path[PATH_CAPACITY];
  char pattern[PATH_CAPACITY];
  char cached_name[PATH_CAPACITY];
  unsigned char search_state[SEARCH_STATE_SIZE];
  alignas(struct dirent) unsigned char entry_record[offsetof(struct dirent,
                                                             d_name) +
                                                    PATH_CAPACITY];
  unsigned cached_attributes;
  long position;
  bool search_started;
  bool exhausted;
  bool has_cached_entry;
};

void closeSearch(DOSDirectory &directory) {
  LIBC_NAMESPACE::__llvm_libc_dos_find_close_ex(directory.search_state,
                                                sizeof(directory.search_state));
}

int resetSearch(DOSDirectory &directory) {
  const int result = LIBC_NAMESPACE::__llvm_libc_dos_find_close_ex(
      directory.search_state, sizeof(directory.search_state));
  directory.search_started = false;
  directory.exhausted = false;
  directory.position = 0;
  return result;
}

int readEntry(DOSDirectory &directory, struct dirent *&entry) {
  entry = nullptr;
  if (directory.exhausted)
    return 1;

  char name[PATH_CAPACITY] = {};
  unsigned attributes = 0;
  if (directory.has_cached_entry) {
    memcpy(name, directory.cached_name, sizeof(name));
    attributes = directory.cached_attributes;
    directory.has_cached_entry = false;
  } else {
    int result;
    if (directory.search_started) {
      result = LIBC_NAMESPACE::__llvm_libc_dos_find_next_ex(
          directory.search_state, sizeof(directory.search_state), name,
          sizeof(name), &attributes, nullptr, nullptr, nullptr);
    } else {
      result = LIBC_NAMESPACE::__llvm_libc_dos_find_first_ex(
          directory.pattern, directory.search_state,
          sizeof(directory.search_state), name, sizeof(name), &attributes,
          nullptr, nullptr, nullptr);
    }

    if (result < 0)
      return -1;
    directory.search_started = true;
    if (result == 1) {
      directory.exhausted = true;
      return 1;
    }
  }

  if (directory.position == LONG_MAX) {
    closeSearch(directory);
    libc_errno = EOVERFLOW;
    return -1;
  }

  size_t name_length = 0;
  while (name_length < sizeof(name) && name[name_length])
    ++name_length;
  if (name_length == sizeof(name)) {
    closeSearch(directory);
    libc_errno = EIO;
    return -1;
  }

  entry = reinterpret_cast<struct dirent *>(directory.entry_record);
  entry->d_ino = 0;
  entry->d_type = (attributes & LIBC_NAMESPACE::dos::DOS_DIRECTORY_ATTRIBUTE)
                      ? DT_DIR
                      : DT_REG;
  memcpy(entry->d_name, name, name_length + 1);
#ifdef __linux__
  entry->d_off = directory.position + 1;
  entry->d_reclen = offsetof(struct dirent, d_name) + name_length + 1;
#endif
  ++directory.position;
  return 0;
}

bool appendSearchPattern(DOSDirectory &directory) {
  size_t length = strlen(directory.path);
  const bool has_separator =
      length != 0 &&
      (directory.path[length - 1] == '\\' || directory.path[length - 1] == '/');
  const size_t separator_length = has_separator ? 0 : 1;
  if (length + separator_length + sizeof("*.*") > sizeof(directory.pattern)) {
    LIBC_NAMESPACE::libc_errno = ENAMETOOLONG;
    return false;
  }

  memcpy(directory.pattern, directory.path, length);
  if (!has_separator)
    directory.pattern[length++] = '\\';
  memcpy(directory.pattern + length, "*.*", sizeof("*.*"));
  return true;
}

} // namespace

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(::DIR *, opendir, (const char *name)) {
  if (!name) {
    libc_errno = EINVAL;
    return nullptr;
  }
  if (!name[0]) {
    libc_errno = ENOENT;
    return nullptr;
  }

  struct stat path_status{};
  if (stat(name, &path_status) < 0)
    return nullptr;
  if (!S_ISDIR(path_status.st_mode)) {
    libc_errno = ENOTDIR;
    return nullptr;
  }

  auto *directory = static_cast<DOSDirectory *>(malloc(sizeof(DOSDirectory)));
  if (!directory) {
    libc_errno = ENOMEM;
    return nullptr;
  }
  memset(directory, 0, sizeof(*directory));

  int path_result;
  if (name[0] == '.' && name[1] == '\0')
    path_result = getcwd(directory->path, sizeof(directory->path)) ? 0 : -1;
  else
    path_result = __llvm_libc_dos_true_name(name, directory->path,
                                            sizeof(directory->path));
  if (path_result < 0 || !appendSearchPattern(*directory)) {
    free(directory);
    return nullptr;
  }

  char first_name[PATH_CAPACITY] = {};
  unsigned first_attributes = 0;
  const int first_result = __llvm_libc_dos_find_first_ex(
      directory->pattern, directory->search_state,
      sizeof(directory->search_state), first_name, sizeof(first_name),
      &first_attributes, nullptr, nullptr, nullptr);
  if (first_result < 0) {
    __llvm_libc_dos_find_close_ex(directory->search_state,
                                  sizeof(directory->search_state));
    free(directory);
    return nullptr;
  }
  directory->search_started = true;
  if (first_result == 1) {
    directory->exhausted = true;
  } else {
    memcpy(directory->cached_name, first_name, sizeof(first_name));
    directory->cached_attributes = first_attributes;
    directory->has_cached_entry = true;
  }
  return reinterpret_cast<::DIR *>(directory);
}

LLVM_LIBC_FUNCTION(struct ::dirent *, readdir, (::DIR * dir)) {
  if (!dir) {
    libc_errno = EINVAL;
    return nullptr;
  }
  auto &directory = *reinterpret_cast<DOSDirectory *>(dir);
  struct dirent *entry = nullptr;
  if (readEntry(directory, entry) != 0)
    return nullptr;
  return entry;
}

LLVM_LIBC_FUNCTION(int, closedir, (::DIR * dir)) {
  if (!dir) {
    libc_errno = EINVAL;
    return -1;
  }
  auto *directory = reinterpret_cast<DOSDirectory *>(dir);
  const int close_result = __llvm_libc_dos_find_close_ex(
      directory->search_state, sizeof(directory->search_state));
  const int close_error = close_result < 0 ? libc_errno : 0;
  free(directory);
  if (close_error) {
    libc_errno = close_error;
    return -1;
  }
  return 0;
}

LLVM_LIBC_FUNCTION(void, rewinddir, (::DIR * dir)) {
  if (!dir) {
    libc_errno = EINVAL;
    return;
  }
  resetSearch(*reinterpret_cast<DOSDirectory *>(dir));
}

LLVM_LIBC_FUNCTION(long, telldir, (::DIR * dir)) {
  if (!dir) {
    libc_errno = EINVAL;
    return -1;
  }
  return reinterpret_cast<DOSDirectory *>(dir)->position;
}

LLVM_LIBC_FUNCTION(void, seekdir, (::DIR * dir, long position)) {
  if (!dir) {
    libc_errno = EINVAL;
    return;
  }
  if (position < 0) {
    libc_errno = EINVAL;
    return;
  }

  auto &directory = *reinterpret_cast<DOSDirectory *>(dir);
  if (resetSearch(directory) < 0)
    return;
  while (directory.position < position) {
    struct dirent *entry = nullptr;
    const int result = readEntry(directory, entry);
    if (result != 0)
      return;
  }
}

} // namespace LIBC_NAMESPACE_DECL
