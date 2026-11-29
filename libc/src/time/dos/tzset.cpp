// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "src/time/tz_variables.h"
#include "src/time/tzset.h"
#include "src/__support/common.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {
namespace {
char utc_name[] = "UTC";
} // namespace

using TZNameArrayType = char *[2];

LLVM_LIBC_VARIABLE(TZNameArrayType, tzname) = {utc_name, utc_name};
LLVM_LIBC_VARIABLE(long, timezone) = 0;
LLVM_LIBC_VARIABLE(int, daylight) = 0;

// DOS32 localtime currently interprets the DOS wall clock as UTC and does not
// parse TZ. Keep tzset consistent with that explicitly limited time model.
LLVM_LIBC_FUNCTION(void, tzset, ()) {}
} // namespace LIBC_NAMESPACE_DECL
