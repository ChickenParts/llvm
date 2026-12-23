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
#include "llvm/ADT/StringSet.h"
#include "llvm/Support/Mutex.h"

#include <atomic>
#include <deque>
#include <memory>
#include <optional>

#if LLVM_ENABLE_THREADS && LLVM_SUPPORTS_STD_THREADS
#include <condition_variable>
#include <mutex>
#include <thread>
#endif

namespace llvm {
class MemoryBuffer;
} // namespace llvm

namespace clang {
namespace dependencies {

struct ModuleCacheEntry {
  llvm::sys::NonRecursiveMutex Mutex;
#if LLVM_ENABLE_THREADS && LLVM_SUPPORTS_STD_THREADS
  std::condition_variable_any CondVar;
#endif
  bool Locked = false;
  unsigned Generation = 0;

  std::atomic<std::time_t> Timestamp = 0;

  enum {
    S_Unknown,
    S_Read,
    /// Written to the module cache, but only kept in memory.
    S_Written,
    /// Written to the module cache and flushed to disk.
    S_Flushed,
  } State = S_Unknown;
  /// The buffer we've read from disk or written to the module cache, if any.
  /// Buffers returned from \c ModuleCache::read() share ownership of this, so
  /// it can be replaced while readers still reference the previous contents.
  std::shared_ptr<const llvm::MemoryBuffer> Buffer;
  /// The modification time of the entry.
  time_t ModTime = 0;
};

using ModuleCacheMapEntry =
    llvm::StringMapEntry<std::unique_ptr<ModuleCacheEntry>>;

struct ModuleCacheEntries {
  llvm::sys::NonRecursiveMutex Mutex;
  llvm::StringMap<std::unique_ptr<ModuleCacheEntry>> Map;

  bool ValidateAgainstInvalidatedPaths = false;
  /// The build session timestamp of the owning service.
  std::time_t BuildSessionTimestamp = 0;

  void addInvalidatedPath(StringRef Path);
  std::optional<bool> isDirectoryInvalidated(StringRef Directory) const;
  void scheduleFlush(ModuleCacheMapEntry &MapEntry);
  void startBackgroundFlushing(AtomicLineLogger &Logger);
  void stopBackgroundFlushing();
  void flushLeftovers(AtomicLineLogger &Logger);
  ~ModuleCacheEntries();

private:
  static void flushEntry(StringRef Path, ModuleCacheEntry &Entry,
                         AtomicLineLogger &Logger, bool ReadBack);
  std::deque<ModuleCacheMapEntry *> FlushEntries;
#if LLVM_ENABLE_THREADS && LLVM_SUPPORTS_STD_THREADS
  std::mutex FlushMutex;
  std::condition_variable FlushCondVar;
  bool StopFlushing = false;
  std::thread Flusher;
#endif
  mutable llvm::sys::NonRecursiveMutex InvalidatedPathsMutex;
  llvm::StringSet<> InvalidatedPaths;
  std::atomic<bool> AnyInvalidatedPaths = false;
};

std::shared_ptr<ModuleCache>
makeInProcessModuleCache(ModuleCacheEntries &Entries, AtomicLineLogger &Logger);

} // namespace dependencies
} // namespace clang

#endif // LLVM_CLANG_DEPENDENCYSCANNING_INPROCESSMODULECACHE_H
