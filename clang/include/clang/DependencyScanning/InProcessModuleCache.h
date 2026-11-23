//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_DEPENDENCYSCANNING_INPROCESSMODULECACHE_H
#define LLVM_CLANG_DEPENDENCYSCANNING_INPROCESSMODULECACHE_H

#include "clang/Basic/AtomicLineLogger.h"
#include "clang/Serialization/ModuleCache.h"
#include "llvm/ADT/StringMap.h"
#include "llvm/Support/Mutex.h"

#include <atomic>
#include <memory>

#if LLVM_ENABLE_THREADS && LLVM_SUPPORTS_STD_THREADS
#include <condition_variable>
#include <mutex>
#endif

namespace llvm {
class MemoryBuffer;
} // namespace llvm

namespace clang {
namespace dependencies {

struct ModuleCacheEntry {
  llvm::sys::NonRecursiveMutex Mutex;
#if LLVM_ENABLE_THREADS && LLVM_SUPPORTS_STD_THREADS
  std::condition_variable CondVar;
#endif
  bool Locked = false;
  unsigned Generation = 0;

  std::atomic<std::time_t> Timestamp = 0;

  enum {
    S_Unknown,
    S_Read,
    S_Written,
  } State = S_Unknown;
  /// The buffer we've read from disk, if any.
  std::unique_ptr<llvm::MemoryBuffer> ReadBuffer;
  /// The buffer we've written to module cache, if any.
  std::unique_ptr<llvm::MemoryBuffer> WrittenBuffer;
  /// The modification time of the entry.
  time_t ModTime = 0;
};

struct ModuleCacheEntries {
  llvm::sys::NonRecursiveMutex Mutex;
  llvm::StringMap<std::unique_ptr<ModuleCacheEntry>> Map;

  /// Flushes all PCMs built in-process to disk.
  void flush();
};

std::shared_ptr<ModuleCache>
makeInProcessModuleCache(ModuleCacheEntries &Entries, AtomicLineLogger &Logger);

} // namespace dependencies
} // namespace clang

#endif // LLVM_CLANG_DEPENDENCYSCANNING_INPROCESSMODULECACHE_H
