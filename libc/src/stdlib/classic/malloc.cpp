//===-- Classic Macintosh implementation of malloc ------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/stdlib/malloc.h"

#include "src/__support/macros/config.h"

#include <Memory.h>
#include <stddef.h>

namespace LIBC_NAMESPACE_DECL {

static constexpr size_t CLASSIC_MAC_MAX_ALLOCATION =
    static_cast<size_t>(0x7fffffffUL);

LLVM_LIBC_FUNCTION(void *, malloc, (size_t size)) {
  if (size > CLASSIC_MAC_MAX_ALLOCATION)
    return nullptr;

  // C permits malloc(0) to return either null or a distinct allocation. Using
  // a one-byte Ptr gives the latter behavior and keeps free() straightforward.
  Size request = static_cast<Size>(size == 0 ? 1 : size);
  return static_cast<void *>(NewPtr(request));
}

} // namespace LIBC_NAMESPACE_DECL
