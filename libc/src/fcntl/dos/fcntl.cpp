// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "src/fcntl/fcntl.h"

#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/fcntl-macros.h"
#include "src/__support/OSUtil/dos/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"

#include <stdarg.h>

namespace LIBC_NAMESPACE_DECL {
namespace {

int fail(int error) {
  libc_errno = error;
  return -1;
}

} // namespace

LLVM_LIBC_FUNCTION(int, fcntl, (int fd, int cmd, ...)) {
  int value = 0;
  int result = 0;
  switch (cmd) {
  case F_GETFD:
    result = dos::getDescriptorFlags(fd, value);
    return result < 0 ? fail(-result) : value;
  case F_GETFL:
    result = dos::getHandleStatusFlags(fd, value);
    return result < 0 ? fail(-result) : value;
  case F_SETFD:
  case F_SETFL: {
    va_list args;
    va_start(args, cmd);
    value = va_arg(args, int);
    va_end(args);
    result = cmd == F_SETFD ? dos::setDescriptorFlags(fd, value)
                            : dos::setHandleStatusFlags(fd, value);
    return result < 0 ? fail(-result) : 0;
  }
  default:
    return fail(EINVAL);
  }
}

} // namespace LIBC_NAMESPACE_DECL
