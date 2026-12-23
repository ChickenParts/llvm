//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Implementation of exit.
///
//===----------------------------------------------------------------------===//

#include "src/stdlib/exit.h"
#include "src/__support/OSUtil/exit.h"
#include "src/__support/common.h"
#include "src/__support/macros/config.h"

#ifdef LIBC_COPT_SUPPORT_THREADS
#include "src/__support/threads/thread.h"
#endif

#ifdef LIBC_COPT_EXIT_FLUSH_STREAMS
#include "src/stdio/fflush_internal.h"
#endif

namespace LIBC_NAMESPACE_DECL {

extern "C" void __cxa_finalize(void *);

#ifdef LIBC_TARGET_OS_IS_DOS32
// Cooperative DOS32 thread runtimes provide this hook to destroy the exiting
// task's emulated TLS before global C++ destructors run. Keep the
// single-threaded runtime independent of the optional scheduler archive.
extern "C" void __dos32_cleanup_exit_tls(void) __attribute__((weak));
#endif

// TODO: use recursive mutex to protect this routine.
[[noreturn]] LLVM_LIBC_FUNCTION(void, exit, (int status)) {
#ifdef LIBC_COPT_SUPPORT_THREADS
  // Call TLS destructors, if supported by the target.
  internal::call_atexit_callbacks();
#endif
#ifdef LIBC_TARGET_OS_IS_DOS32
  if (__dos32_cleanup_exit_tls)
    __dos32_cleanup_exit_tls();
#endif
  __cxa_finalize(nullptr);
#ifdef LIBC_COPT_EXIT_FLUSH_STREAMS
  // C23 7.24.4.4: streams are flushed after the atexit handlers have run.
  internal::flush_all_streams();
#endif
  internal::exit(status);
}

} // namespace LIBC_NAMESPACE_DECL
