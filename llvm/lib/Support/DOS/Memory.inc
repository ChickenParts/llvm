//===- DOS/Memory.inc - DOS32 memory handling -------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Support/Process.h"
#include <cstdlib>
#include <cstring>
#include <limits>

using namespace llvm;
using namespace llvm::sys;

MemoryBlock Memory::allocateMappedMemory(size_t NumBytes, const MemoryBlock *,
                                         unsigned Flags, std::error_code &EC) {
  EC.clear();
  if (NumBytes == 0)
    return {};

  // DPMI 0.9 offers no page-level protection controls. Use the process heap
  // for writable buffers and reject other protection requests explicitly.
  constexpr unsigned ReadWrite = MF_READ | MF_WRITE;
  if ((Flags & MF_RWE_MASK) != ReadWrite ||
      (Flags & ~(MF_RWE_MASK | MF_HUGE_HINT))) {
    EC = std::make_error_code(std::errc::operation_not_supported);
    return {};
  }

  size_t PageSize = Process::getPageSizeEstimate();
  if (NumBytes > std::numeric_limits<size_t>::max() - (PageSize - 1)) {
    EC = std::make_error_code(std::errc::not_enough_memory);
    return {};
  }
  size_t Size = (NumBytes + PageSize - 1) & ~(PageSize - 1);
  void *Ptr = std::aligned_alloc(PageSize, Size);
  if (!Ptr) {
    EC = std::make_error_code(std::errc::not_enough_memory);
    return {};
  }

  // Match the zero-filled anonymous mappings provided by other platforms.
  // FileOutputBuffer relies on this for gaps and NOBITS regions in its output.
  std::memset(Ptr, 0, Size);
  MemoryBlock Block(Ptr, Size);
  Block.Flags = ReadWrite;
  return Block;
}

std::error_code Memory::releaseMappedMemory(MemoryBlock &Block) {
  std::free(Block.base());
  Block = MemoryBlock();
  return {};
}

std::error_code Memory::protectMappedMemory(const MemoryBlock &Block,
                                            unsigned Flags) {
  if (!Block.base())
    return std::make_error_code(std::errc::invalid_argument);
  if (Flags != Block.Flags)
    return std::make_error_code(std::errc::operation_not_supported);
  return {};
}

void Memory::InvalidateInstructionCache(const void *, size_t) {}
