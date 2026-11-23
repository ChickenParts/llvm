// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_CONFIG_DOS_APP_H
#define LLVM_LIBC_CONFIG_DOS_APP_H

#include "hdr/stdint_proxy.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

struct AppProperties {
  uintptr_t *env_ptr;
};

extern AppProperties app;

} // namespace LIBC_NAMESPACE_DECL

#endif // LLVM_LIBC_CONFIG_DOS_APP_H
