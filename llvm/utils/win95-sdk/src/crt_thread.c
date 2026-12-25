// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdlib.h>

extern void *__llvm_win95_tls_get(volatile long *key);
extern void __llvm_win95_tls_set(volatile long *key, void *value);

struct thread_dtor {
  void (*function)(void *);
  void *object;
  struct thread_dtor *next;
};

static volatile long dtor_key = -1;

int __cdecl __cxa_thread_atexit(void (*function)(void *), void *object,
                               void *dso) {
  // This runtime instance belongs to exactly one PE image.
  (void)dso;
  struct thread_dtor *entry = malloc(sizeof(*entry));
  if (!entry)
    return -1;
  entry->function = function;
  entry->object = object;
  entry->next = __llvm_win95_tls_get(&dtor_key);
  __llvm_win95_tls_set(&dtor_key, entry);
  return 0;
}

void __llvm_win95_run_thread_dtors(void) {
  struct thread_dtor *entry;
  while ((entry = __llvm_win95_tls_get(&dtor_key)) != NULL) {
    __llvm_win95_tls_set(&dtor_key, entry->next);
    entry->function(entry->object);
    free(entry);
  }
}
