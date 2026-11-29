// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "src/time/tzset.h"
#include "src/__support/common.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {
// DOS32 localtime currently interprets the DOS wall clock as UTC and does not
// parse TZ. Keep tzset consistent with that explicitly limited time model.
LLVM_LIBC_FUNCTION(void, tzset, ()) {}
} // namespace LIBC_NAMESPACE_DECL
