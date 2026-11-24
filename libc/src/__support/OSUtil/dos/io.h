// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H
#define LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H

#include "hdr/types/size_t.h"
#include "hdr/types/ssize_t.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

int setmode(int fd, int mode);

namespace dos {

// Transfer at most DOS32_TRANSFER_SIZE bytes and return negative errno on
// error.
ssize_t writeHandle(unsigned handle, const char *buffer, size_t size);

// Standard streams keep their historical stdio translation until setmode has
// explicitly selected a descriptor mode.
bool descriptorModeIsSet(int fd);

} // namespace dos

// Execute an explicit DOS pathname synchronously with the inherited
// environment. Return DOS's termination type and status in AH and AL, or
// return -1 and set errno when DOS could not load the child.
extern "C" int __llvm_libc_dos_exec_wait(const char *path,
                                         const char *command_tail);

} // namespace LIBC_NAMESPACE_DECL

#endif // LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H
