//===- llvm/Support/Mutex.h - Mutex Operating System Concept -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file declares the llvm::sys::Mutex class.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_SUPPORT_MUTEX_H
#define LLVM_SUPPORT_MUTEX_H

#include "llvm/Support/Threading.h"
#include <cassert>
#if LLVM_SUPPORTS_STD_THREADS
#include <mutex>
#endif

namespace llvm
{
  namespace sys
  {
    /// SmartMutex - A mutex with a compile time constant parameter that
    /// indicates whether this mutex should become a no-op when we're not
    /// running in multithreaded mode.
    template<bool mt_only>
    class SmartMutex {
#if LLVM_SUPPORTS_STD_THREADS
      std::recursive_mutex impl;
#endif
      unsigned acquired = 0;

    public:
      bool lock() {
#if LLVM_SUPPORTS_STD_THREADS
        if (!mt_only || llvm_is_multithreaded()) {
          impl.lock();
          return true;
        }
#endif
        // Single-threaded debugging code.  This would be racy in
        // multithreaded mode, but provides not basic checks in single
        // threaded mode.
        ++acquired;
        return true;
      }

      bool unlock() {
#if LLVM_SUPPORTS_STD_THREADS
        if (!mt_only || llvm_is_multithreaded()) {
          impl.unlock();
          return true;
        }
#endif
        // Single-threaded debugging code.  This would be racy in
        // multithreaded mode, but provides not basic checks in single
        // threaded mode.
        assert(acquired && "Lock not acquired before release!");
        --acquired;
        return true;
      }

      bool try_lock() {
#if LLVM_SUPPORTS_STD_THREADS
        if (!mt_only || llvm_is_multithreaded())
          return impl.try_lock();
#endif
        ++acquired;
        return true;
      }
    };

    /// Mutex - A standard, always enforced mutex.
    using Mutex = SmartMutex<false>;

#if LLVM_SUPPORTS_STD_THREADS
    template <bool mt_only>
    using SmartScopedLock = std::lock_guard<SmartMutex<mt_only>>;
#else
    template <bool mt_only> class SmartScopedLock {
      SmartMutex<mt_only> &M;

    public:
      explicit SmartScopedLock(SmartMutex<mt_only> &M) : M(M) { M.lock(); }
      SmartScopedLock(const SmartScopedLock &) = delete;
      SmartScopedLock &operator=(const SmartScopedLock &) = delete;
      ~SmartScopedLock() { M.unlock(); }
    };
#endif

    using ScopedLock = SmartScopedLock<false>;

    /// Non-recursive locking with a single-threaded fallback when the C++
    /// standard library does not provide mutexes.
#if LLVM_SUPPORTS_STD_THREADS
    using NonRecursiveMutex = std::mutex;
    using NonRecursiveScopedLock = std::lock_guard<NonRecursiveMutex>;
#else
    using NonRecursiveMutex = Mutex;
    using NonRecursiveScopedLock = ScopedLock;
#endif
  }
}

#endif
