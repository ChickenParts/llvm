// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <dos32/thread_runtime.h>

extern "C" int dos32_thread_api_probe(void) {
  dos32_thread_t initial_id = dos32_thread_self();
  if (initial_id == 0)
    return DOS32_THREAD_INVALID;
  dos32_thread_yield();
  return dos32_thread_self() == initial_id ? DOS32_THREAD_OK
                                           : DOS32_THREAD_INVALID;
}
