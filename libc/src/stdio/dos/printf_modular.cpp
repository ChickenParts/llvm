// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "src/stdio/printf.h"
#include "src/stdio/vprintf.h"

#include "src/__support/common.h"

#include <stdarg.h>

namespace LIBC_NAMESPACE_DECL {

LLVM_LIBC_FUNCTION(int, __printf_modular,
                   (const char *__restrict format, ...)) {
  va_list args;
  va_start(args, format);
  int result = LIBC_NAMESPACE::vprintf(format, args);
  va_end(args);
  return result;
}

} // namespace LIBC_NAMESPACE_DECL
