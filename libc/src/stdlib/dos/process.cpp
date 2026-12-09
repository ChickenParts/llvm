// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "hdr/errno_macros.h"
#include "hdr/signal_macros.h"
#include "include/llvm-libc-macros/dos/sys-stat-macros.h"
#include "include/llvm-libc-macros/dos/sys-wait-macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/__support/macros/config.h"
#include "src/stdlib/system.h"
#include "src/sys/stat/stat.h"
#include "src/sys/wait/wait.h"
#include "src/sys/wait/waitpid.h"
#include "src/unistd/environ.h"
#include "src/unistd/execl.h"
#include "src/unistd/execle.h"
#include "src/unistd/execv.h"
#include "src/unistd/execve.h"
#include "src/unistd/getppid.h"
#include <dos32/process.h>
#include <stdint.h>

extern "C" uint16_t __llvm_libc_dos_parent_psp;
extern "C" uint16_t __llvm_libc_dos_environment_size;

namespace LIBC_NAMESPACE_DECL {
namespace {
int unsupportedExec(const char *path) {
  libc_errno = path ? ENOTSUP : EFAULT;
  return -1;
}

using EnvironmentByte =
    const volatile unsigned char __attribute__((address_space(256)));
EnvironmentByte &originalEnvironmentByte(unsigned offset) {
  // On x86 address space 256 uses the GS segment set up by the DOS loader.
  return *reinterpret_cast<EnvironmentByte *>(offset);
}

// GS addresses the original bounded DOS environment block. The EXEC helper
// inherits that block, so reject changed environments instead of passing stale
// variables to the command interpreter.
bool originalEnvironment() {
  unsigned index = 0;
  if (!environ)
    return false;
  for (char **entry = environ; *entry; ++entry) {
    for (const char *p = *entry;; ++p) {
      if (index >= __llvm_libc_dos_environment_size)
        return false;
      if (originalEnvironmentByte(index++) != static_cast<unsigned char>(*p))
        return false;
      if (!*p)
        break;
    }
  }
  if (index >= __llvm_libc_dos_environment_size)
    return false;
  return originalEnvironmentByte(index) == 0;
}

const char *commandInterpreter() {
  if (!environ)
    return nullptr;
  constexpr char key[] = "COMSPEC=";
  for (char **entry = environ; *entry; ++entry) {
    unsigned i = 0;
    for (; key[i] && (*entry)[i] == key[i]; ++i) {
    }
    if (!key[i])
      return *entry + i;
  }
  return nullptr;
}
} // namespace

LLVM_LIBC_FUNCTION(pid_t, getppid, ()) {
  return static_cast<pid_t>(__llvm_libc_dos_parent_psp);
}
LLVM_LIBC_FUNCTION(int, execl, (const char *path, const char *, ...)) {
  return unsupportedExec(path);
}
LLVM_LIBC_FUNCTION(int, execle, (const char *path, const char *, ...)) {
  return unsupportedExec(path);
}
LLVM_LIBC_FUNCTION(int, execv, (const char *path, char *const *)) {
  return unsupportedExec(path);
}
LLVM_LIBC_FUNCTION(int, execve,
                   (const char *path, char *const *, char *const *)) {
  return unsupportedExec(path);
}
LLVM_LIBC_FUNCTION(pid_t, waitpid, (pid_t, int *, int options)) {
  libc_errno = options & ~(WNOHANG | WUNTRACED | WCONTINUED) ? EINVAL : ECHILD;
  return -1;
}
LLVM_LIBC_FUNCTION(pid_t, wait, (int *status)) {
  return LIBC_NAMESPACE::waitpid(-1, status, 0);
}
LLVM_LIBC_FUNCTION(int, system, (const char *command)) {
  const char *shell = commandInterpreter();
  struct stat shell_stat{};
  const bool available = shell && *shell &&
                         LIBC_NAMESPACE::stat(shell, &shell_stat) == 0 &&
                         S_ISREG(shell_stat.st_mode);
  if (!command)
    return available ? 1 : 0;
  if (!available) {
    libc_errno = ENOENT;
    return -1;
  }
  if (!originalEnvironment()) {
    libc_errno = ENOTSUP;
    return -1;
  }
  char tail[127] = " /C ";
  unsigned n = 4;
  for (const char *p = command; *p; ++p) {
    if (n == sizeof(tail) - 1 || *p == '\r' || *p == '\n') {
      libc_errno = E2BIG;
      return -1;
    }
    tail[n++] = *p;
  }
  tail[n] = 0;
  int status = __llvm_libc_dos_exec_wait(shell, tail);
  if (status < 0)
    return -1;
  switch ((status >> 8) & 0xff) {
  case 0:
    return (status & 0xff) << 8;
  case 1:
    return SIGINT;
  case 2:
    return SIGABRT;
  default:
    libc_errno = ENOTSUP;
    return -1;
  }
}

extern "C" int dos32_spawn_wait(const char *path, const char *command_tail,
                                dos32_process_status *status) {
  if (!path || !command_tail || !status) {
    libc_errno = EFAULT;
    return -1;
  }

  const int saved_errno = libc_errno;
  const int dos_status = __llvm_libc_dos_exec_wait(path, command_tail);
  if (dos_status < 0)
    return -1;

  status->termination_type = static_cast<uint8_t>((dos_status >> 8) & 0xff);
  status->exit_code = static_cast<uint8_t>(dos_status & 0xff);
  libc_errno = saved_errno;
  return 0;
}
} // namespace LIBC_NAMESPACE_DECL
