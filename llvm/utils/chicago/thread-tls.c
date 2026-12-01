// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#define WIN32_LEAN_AND_MEAN
#include <stdlib.h>
#include <windows.h>

// Bind the kernel routine. The compiler intrinsic can emit CMPXCHG, which
// the 80386 does not implement.
__declspec(dllimport) LONG WINAPI
chicago_compare_exchange(volatile LONG *, LONG, LONG)
    __asm__("_InterlockedCompareExchange@12");

// Keys belong to a statically linked process runtime. Each key is initialized
// to -1 and, after publication, remains allocated for the process lifetime.
static LONG read_key(volatile LONG *key) {
  return chicago_compare_exchange(key, -1, -1);
}

void *__llvm_chicago_tls_get(volatile LONG *key) {
  LONG slot = read_key(key);
  if (slot == -1)
    return NULL;
  DWORD error = GetLastError();
  void *value = TlsGetValue((DWORD)slot);
  SetLastError(error);
  return value;
}

void __llvm_chicago_tls_set(volatile LONG *key, void *value) {
  DWORD error = GetLastError();
  LONG slot = read_key(key);
  if (slot == -1) {
    DWORD candidate = TlsAlloc();
    if (candidate == TLS_OUT_OF_INDEXES)
      abort();
    slot = chicago_compare_exchange(key, (LONG)candidate, -1);
    if (slot == -1)
      slot = (LONG)candidate;
    else if (!TlsFree(candidate))
      abort();
  }
  if (!TlsSetValue((DWORD)slot, value))
    abort();
  SetLastError(error);
}
