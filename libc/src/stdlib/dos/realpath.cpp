//===-- DOS32 realpath ----------------------------------------------------===//
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "src/stdlib/realpath.h"
#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/sys-stat-macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/stdlib/malloc.h"
#include "src/sys/stat/stat.h"

namespace LIBC_NAMESPACE_DECL {
namespace {
constexpr size_t PATH_CAPACITY = dos::DOS_LFN_FIND_NAME_SIZE;
bool separator(char c) { return c == '/' || c == '\\'; }
bool letter(char c) { return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z'); }
char *failPath(int error) {
  libc_errno = error;
  return nullptr;
}
} // namespace

LLVM_LIBC_FUNCTION(char *, realpath,
                   (const char *__restrict path, char *__restrict resolved)) {
  if (!path)
    return failPath(EINVAL);
  if (!*path)
    return failPath(ENOENT);
  size_t input_length = 0;
  while (input_length < PATH_CAPACITY && path[input_length])
    ++input_length;
  if (input_length == PATH_CAPACITY)
    return failPath(ENAMETOOLONG);

  const char *p = path;
  unsigned drive = 0;
  if (letter(p[0]) && p[1] == ':') {
    char c = p[0];
    if (c >= 'a')
      c -= 'a' - 'A';
    drive = static_cast<unsigned>(c - 'A' + 1);
    p += 2;
  }
  char current[PATH_CAPACITY];
  if (!dos32_getdcwd(drive, current, sizeof(current)))
    return nullptr;
  size_t length = 0;
  while (current[length]) {
    if (current[length] == '\\')
      current[length] = '/';
    ++length;
  }
  if (separator(*p)) {
    length = 3;
    current[length] = '\0';
  }
  struct stat st;
  if (stat(current, &st) < 0)
    return nullptr;
  if (!S_ISDIR(st.st_mode))
    return failPath(ENOTDIR);

  while (*p) {
    while (separator(*p))
      ++p;
    if (!*p)
      break;
    const char *component = p;
    while (*p && !separator(*p))
      ++p;
    size_t count = static_cast<size_t>(p - component);
    if (count == 1 && component[0] == '.')
      continue;
    if (count == 2 && component[0] == '.' && component[1] == '.') {
      while (length > 3 && current[length - 1] != '/')
        --length;
      if (length > 3)
        --length;
      current[length] = '\0';
      continue;
    }
    size_t extra = length > 3 ? 1 : 0;
    if (count >= PATH_CAPACITY - length - extra)
      return failPath(ENAMETOOLONG);
    if (extra)
      current[length++] = '/';
    for (size_t i = 0; i < count; ++i)
      current[length++] = component[i];
    current[length] = '\0';
    if (stat(current, &st) < 0)
      return nullptr;
    if (!S_ISREG(st.st_mode) && !S_ISDIR(st.st_mode))
      return failPath(ENOTSUP);
    if (*p && !S_ISDIR(st.st_mode))
      return failPath(ENOTDIR);
  }

  char canonical[PATH_CAPACITY];
  if (__llvm_libc_dos_true_name(current, canonical, sizeof(canonical)) < 0)
    return nullptr;
  if (!letter(canonical[0]) || canonical[1] != ':' ||
      !separator(canonical[2]))
    return failPath(ENOTSUP);
  size_t canonical_length = 0;
  while (canonical[canonical_length]) {
    if (canonical[canonical_length] == '\\')
      canonical[canonical_length] = '/';
    ++canonical_length;
  }
  if (!resolved) {
    resolved = static_cast<char *>(malloc(canonical_length + 1));
    if (!resolved)
      return failPath(ENOMEM);
  }
  for (size_t i = 0; i <= canonical_length; ++i)
    resolved[i] = canonical[i];
  return resolved;
}
} // namespace LIBC_NAMESPACE_DECL
