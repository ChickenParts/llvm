//===-- Classic Macintosh implementation of calloc ------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/stdlib/calloc.h"

#include "src/__support/macros/config.h"

#include <Memory.h>
#include <stddef.h>

namespace LIBC_NAMESPACE_DECL {

static constexpr size_t CLASSIC_MAC_MAX_ALLOCATION =
    static_cast<size_t>(0x7fffffffUL);

LLVM_LIBC_FUNCTION(void *, calloc, (size_t count, size_t size)) {
  if (size != 0 && count > CLASSIC_MAC_MAX_ALLOCATION / size)
    return nullptr;

  size_t total = count * size;
  if (total > CLASSIC_MAC_MAX_ALLOCATION)
    return nullptr;

  Size request = static_cast<Size>(total == 0 ? 1 : total);
  return static_cast<void *>(NewPtrClear(request));
}

} // namespace LIBC_NAMESPACE_DECL
