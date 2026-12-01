//===- ChicagoThreadlessAtomics.cpp --------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// These routines implement the i386 COFF ABI for the 64-bit libatomic entry
// points referenced by the Chicago hosted lld-link build. They are deliberately
// available only with LLD_CHICAGO_THREADLESS_ATOMICS and
// LLVM_ENABLE_THREADS=OFF. The build's parallelFor implementation is serial in
// that configuration, so the in-process callers audited for this build do not
// race. These routines do not provide atomicity for multiple threads, signal
// handlers, or shared memory across processes. Memory-order arguments are
// consequently no-ops.

using uint64_t = unsigned long long;

extern "C" {

uint64_t __atomic_load_8(const volatile void *ptr, int) {
  return *static_cast<const volatile uint64_t *>(ptr);
}

void __atomic_store_8(volatile void *ptr, uint64_t value, int) {
  *static_cast<volatile uint64_t *>(ptr) = value;
}

uint64_t __atomic_fetch_add_8(volatile void *ptr, uint64_t value, int) {
  volatile uint64_t *word = static_cast<volatile uint64_t *>(ptr);
  uint64_t old = *word;
  *word = old + value;
  return old;
}

bool __atomic_compare_exchange_8(volatile void *ptr, void *expected,
                                 uint64_t desired, int, int) {
  volatile uint64_t *word = static_cast<volatile uint64_t *>(ptr);
  uint64_t observed = *word;
  uint64_t *expectedWord = static_cast<uint64_t *>(expected);
  if (observed == *expectedWord) {
    *word = desired;
    return true;
  }
  *expectedWord = observed;
  return false;
}

} // extern "C"
