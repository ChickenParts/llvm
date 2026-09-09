//===-- Classic Macintosh implementation of realloc -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/stdlib/realloc.h"

#include "src/__support/macros/config.h"
#include "src/string/memory_utils/inline_memcpy.h"

#include <Memory.h>
#include <stddef.h>

namespace LIBC_NAMESPACE_DECL {

static constexpr size_t CLASSIC_MAC_MAX_ALLOCATION =
    static_cast<size_t>(0x7fffffffUL);

LLVM_LIBC_FUNCTION(void *, realloc, (void *pointer, size_t size)) {
  if (pointer == nullptr) {
    if (size > CLASSIC_MAC_MAX_ALLOCATION)
      return nullptr;
    Size request = static_cast<Size>(size == 0 ? 1 : size);
    return static_cast<void *>(NewPtr(request));
  }

  if (size == 0) {
    DisposePtr(static_cast<Ptr>(pointer));
    return nullptr;
  }
  if (size > CLASSIC_MAC_MAX_ALLOCATION)
    return nullptr;

  Size old_size = GetPtrSize(static_cast<Ptr>(pointer));
  if (old_size < 0)
    return nullptr;
  if (static_cast<size_t>(old_size) == size)
    return pointer;

  Ptr replacement = NewPtr(static_cast<Size>(size));
  if (replacement == nullptr)
    return nullptr;

  size_t copy_size = static_cast<size_t>(old_size);
  if (copy_size > size)
    copy_size = size;
  inline_memcpy(replacement, pointer, copy_size);
  DisposePtr(static_cast<Ptr>(pointer));
  return static_cast<void *>(replacement);
}

} // namespace LIBC_NAMESPACE_DECL
