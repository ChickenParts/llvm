// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H
#define LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H

#include "hdr/types/size_t.h"
#include "hdr/types/ssize_t.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {
namespace dos {

// Transfer at most DOS32_TRANSFER_SIZE bytes and return negative errno on
// error.
ssize_t writeHandle(unsigned handle, const char *buffer, size_t size);

} // namespace dos
} // namespace LIBC_NAMESPACE_DECL

#endif // LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H
