//===-- Implementation of libc_errno --------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/__support/libc_errno.h"
#include "src/__support/macros/attributes.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

#if LIBC_ERRNO_MODE != LIBC_ERRNO_MODE_SYSTEM_INLINE

#if LIBC_ERRNO_MODE == LIBC_ERRNO_MODE_UNDEFINED

void Errno::operator=(int) {}
Errno::operator int() { return 0; }

#elif LIBC_ERRNO_MODE == LIBC_ERRNO_MODE_THREAD_LOCAL

namespace {
LIBC_THREAD_LOCAL int thread_errno;
}

extern "C" int *__llvm_libc_errno() noexcept { return &thread_errno; }

void Errno::operator=(int a) { thread_errno = a; }
Errno::operator int() { return thread_errno; }

#elif LIBC_ERRNO_MODE == LIBC_ERRNO_MODE_SHARED

#ifdef LIBC_TARGET_OS_IS_DOS32
// Keep single-threaded links independent of the optional pthread archive.
extern "C" int *__dos32_pthread_errno_ptr(void) __attribute__((weak));
#endif

namespace {
int shared_errno;

int *errno_location() {
#ifdef LIBC_TARGET_OS_IS_DOS32
  if (__dos32_pthread_errno_ptr)
    return __dos32_pthread_errno_ptr();
#endif
  return &shared_errno;
}
} // namespace

extern "C" int *__llvm_libc_errno() noexcept { return errno_location(); }

void Errno::operator=(int a) { *errno_location() = a; }
Errno::operator int() { return *errno_location(); }

#elif LIBC_ERRNO_MODE == LIBC_ERRNO_MODE_EXTERNAL

void Errno::operator=(int a) { *__llvm_libc_errno() = a; }
Errno::operator int() { return *__llvm_libc_errno(); }

#endif

// Define the global `libc_errno` instance.
Errno libc_errno;

#endif // LIBC_ERRNO_MODE != LIBC_ERRNO_MODE_SYSTEM_INLINE

} // namespace LIBC_NAMESPACE_DECL
