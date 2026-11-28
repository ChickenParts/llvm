//===- VxDResources.h -------------------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLD_COFF_VXDRESOURCES_H
#define LLD_COFF_VXDRESOURCES_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/Support/MemoryBuffer.h"

namespace lld::coff {
class COFFLinkerContext;

void appendVxDVersionResource(COFFLinkerContext &ctx,
                              llvm::ArrayRef<llvm::MemoryBufferRef> resources);
} // namespace lld::coff

#endif
