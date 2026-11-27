//===- DOS/Threading.inc - DOS32 Threading Implementation ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <dos32/thread_runtime.h>

static int computeHostNumHardwareThreads() { return 1; }

uint64_t llvm::get_threadid() { return dos32_thread_self(); }

uint32_t llvm::get_max_thread_name_length() { return 0; }

void llvm::set_thread_name(const Twine &Name) { (void)Name; }

void llvm::get_thread_name(SmallVectorImpl<char> &Name) { Name.clear(); }

llvm::BitVector llvm::get_thread_affinity_mask() { return {}; }

unsigned llvm::get_cpus() { return 1; }

int llvm::get_physical_cores() { return 1; }

llvm::SetThreadPriorityResult
llvm::set_thread_priority(llvm::ThreadPriority Priority) {
  (void)Priority;
  return llvm::SetThreadPriorityResult::FAILURE;
}

void llvm::ThreadPoolStrategy::apply_thread_strategy(
    unsigned ThreadPoolNum) const {
  (void)ThreadPoolNum;
}
