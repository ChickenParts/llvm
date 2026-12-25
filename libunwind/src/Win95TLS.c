// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdlib.h>
#include <windows.h>

struct win95_tls_key {
  volatile long *address;
  DWORD slot;
  struct win95_tls_key *next;
};

static struct win95_tls_key *keys;

// Each key belongs to a single statically linked runtime instance. Once
// published, its Win32 TLS index remains allocated for that instance's life.
// Use compiler-rt's 80386 atomics rather than the unavailable Win95
// InterlockedCompareExchange export.
void *__llvm_win95_tls_get(volatile long *key) {
  DWORD error = GetLastError();
  long slot = __atomic_load_n(key, __ATOMIC_ACQUIRE);
  void *value = slot == -1 ? NULL : TlsGetValue((DWORD)slot);
  SetLastError(error);
  return value;
}

void __llvm_win95_tls_set(volatile long *key, void *value) {
  DWORD error = GetLastError();
  long slot = __atomic_load_n(key, __ATOMIC_ACQUIRE);
  if (slot == -1) {
    DWORD candidate = TlsAlloc();
    if (candidate == TLS_OUT_OF_INDEXES)
      abort();
    if (__atomic_compare_exchange_n(key, &slot, (long)candidate, 0,
                                    __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) {
      slot = (long)candidate;
      struct win95_tls_key *record = malloc(sizeof(*record));
      if (!record)
        abort();
      record->address = key;
      record->slot = candidate;
      record->next = __atomic_load_n(&keys, __ATOMIC_ACQUIRE);
      while (!__atomic_compare_exchange_n(&keys, &record->next, record, 0,
                                          __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE))
        ;
    } else if (!TlsFree(candidate))
      abort();
  }
  if (!TlsSetValue((DWORD)slot, value))
    abort();
  SetLastError(error);
}

// The SDK invokes this after module destructors and after all threads using
// this runtime instance have exited or detached from it.
void __llvm_win95_tls_module_cleanup(void) {
  DWORD error = GetLastError();
  while (keys) {
    struct win95_tls_key *record = keys;
    keys = record->next;
    *record->address = -1;
    if (!TlsFree(record->slot))
      abort();
    free(record);
  }
  SetLastError(error);
}
