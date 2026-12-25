//===- Utils.h ------------------------------------------------*- C++-*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
//
// The file declares utils functions that can be shared across archs.
//
//===----------------------------------------------------------------------===//

#ifndef LLD_UTILS_H
#define LLD_UTILS_H

#include "llvm/ADT/StringRef.h"
#include "llvm/Config/llvm-config.h"

#include <atomic>

namespace lld {
namespace utils {

/// Symbols can be appended with "(.__uniq.xxxx)?(.llvm.yyyy)?(.Tgm)?" where
/// "xxxx" and "yyyy" are numbers that could change between builds, and .Tgm is
/// the global merge functions suffix
/// (see GlobalMergeFunc::MergingInstanceSuffix). We need to use the root symbol
/// name before this suffix so these symbols can be matched with profiles which
/// may have different suffixes.
llvm::StringRef getRootSymbol(llvm::StringRef Name);

/// Accesses `x` as an atomic, like std::atomic_ref in C++20. Any thread may use
/// this while others access `x` the same way, but every access to `x` that can
/// overlap one of those must go through it as well. Technically UB but safe in
/// practice. There's no other real option for emulating atomic_ref in C++17.
#if !LLVM_ENABLE_THREADS
// The threadless linker has no overlapping accesses to these values. Keep
// their native storage rather than treating it as a possibly locking atomic.
template <typename T> class ThreadlessAtomicRef {
  T &Value;

public:
  explicit ThreadlessAtomicRef(T &V) : Value(V) {}
  T load(std::memory_order) const { return Value; }
  void store(T New, std::memory_order) { Value = New; }
  T exchange(T New, std::memory_order) {
    T Old = Value;
    Value = New;
    return Old;
  }
  T fetch_or(T Mask, std::memory_order) {
    T Old = Value;
    Value |= Mask;
    return Old;
  }
};

template <typename T> ThreadlessAtomicRef<T> atomicRef(T &x) {
  return ThreadlessAtomicRef<T>(x);
}
#else
template <typename T> std::atomic<T> &atomicRef(T &x) {
  static_assert(sizeof(std::atomic<T>) == sizeof(T) &&
                    alignof(std::atomic<T>) == alignof(T) &&
                    std::atomic<T>::is_always_lock_free,
                "std::atomic<T> must have the same representation as T");
  return reinterpret_cast<std::atomic<T> &>(x);
}

template <typename T> const std::atomic<T> &atomicRef(const T &x) {
  return atomicRef(const_cast<T &>(x));
}
#endif
} // namespace utils
} // namespace lld

#endif
