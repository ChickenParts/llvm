//===-- DOS implementation of kill ---------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/signal/kill.h"

#include "hdr/errno_macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/signal/raise.h"
#include "src/signal/sigaction.h"
#include "src/unistd/getpid.h"

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, kill, (pid_t pid, int sig)) {
  if (sig != 0 && LIBC_NAMESPACE::sigaction(sig, nullptr, nullptr) != 0)
    return -1;

  const pid_t self = static_cast<pid_t>(LIBC_NAMESPACE::getpid());
  if (pid == self)
    return sig == 0 ? 0 : LIBC_NAMESPACE::raise(sig);

  // DOS32 has no process groups or process enumeration API.
  if (pid <= 0) {
    libc_errno = ENOTSUP;
    return -1;
  }
  libc_errno = ESRCH;
  return -1;
}

} // namespace LIBC_NAMESPACE_DECL
