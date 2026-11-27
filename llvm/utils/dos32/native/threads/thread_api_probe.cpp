// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "thread_runtime.h"

extern "C" int dos32_thread_api_probe(void) {
  if (dos32_thread_self() != 0)
    return DOS32_THREAD_INVALID;
  dos32_thread_yield();
  return dos32_thread_self() == 0 ? DOS32_THREAD_OK : DOS32_THREAD_INVALID;
}
