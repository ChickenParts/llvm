// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdatomic.h>
#include <stdio.h>
#include <stdint.h>

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

enum { iterations = 300 };

static HANDLE start;
static _Atomic uint8_t small;
static _Atomic uint16_t medium;
static _Atomic uint32_t counter;
static _Atomic uint64_t wide;
static _Atomic uint32_t phase;
static _Atomic uint32_t acknowledged;
static unsigned payload;

struct record {
  uint32_t words[3];
};
static _Atomic(struct record) generic;

static DWORD WINAPI worker(void *argument) {
  if (WaitForSingleObject(start, INFINITE) != WAIT_OBJECT_0)
    return 10;

  for (unsigned i = 1; i <= iterations; ++i) {
    atomic_fetch_add_explicit(&small, 1, memory_order_relaxed);
    atomic_fetch_add_explicit(&medium, 2, memory_order_relaxed);
    atomic_fetch_add_explicit(&counter, 3, memory_order_seq_cst);
    atomic_fetch_add_explicit(&wide, UINT64_C(0x100000001), memory_order_seq_cst);
    if (!argument) {
      payload = i ^ 0x386u;
      atomic_store_explicit(&phase, i, memory_order_release);
      while (atomic_load_explicit(&acknowledged, memory_order_acquire) != i)
        Sleep(0);
    } else {
      while (atomic_load_explicit(&phase, memory_order_acquire) != i)
        Sleep(0);
      if (payload != (i ^ 0x386u))
        ExitProcess(11);
      atomic_store_explicit(&acknowledged, i, memory_order_release);
    }
  }
  return 0;
}

static unsigned run(void) {
  if (atomic_is_lock_free(&small) || atomic_is_lock_free(&medium) ||
      atomic_is_lock_free(&counter) || atomic_is_lock_free(&wide) ||
      atomic_is_lock_free(&generic))
    return 20;

  start = CreateEventA(NULL, TRUE, FALSE, NULL);
  if (!start)
    return 21;
  unsigned second = 1;
  HANDLE threads[2] = {CreateThread(NULL, 0, worker, NULL, 0, NULL),
                       CreateThread(NULL, 0, worker, &second, 0, NULL)};
  if (!threads[0] || !threads[1] || !SetEvent(start))
    return 22;
  for (unsigned i = 0; i != 2; ++i) {
    DWORD result;
    if (WaitForSingleObject(threads[i], INFINITE) != WAIT_OBJECT_0 ||
        !GetExitCodeThread(threads[i], &result) || !CloseHandle(threads[i]))
      return 23;
    if (result)
      return result;
  }
  if (!CloseHandle(start))
    return 24;
  if (atomic_load(&small) != (uint8_t)(2 * iterations) ||
      atomic_load(&medium) != 4u * iterations ||
      atomic_load(&counter) != 6u * iterations ||
      atomic_load(&wide) != UINT64_C(0x100000001) * (2 * iterations))
    return 25;

  uint32_t expected = 9;
  if (atomic_compare_exchange_strong(&counter, &expected, 12) ||
      expected != 6u * iterations ||
      !atomic_compare_exchange_strong(&counter, &expected, 12) ||
      atomic_exchange(&counter, 8) != 12 || atomic_load(&counter) != 8)
    return 26;

  const struct record first = {{1, 2, 3}}, second_record = {{5, 6, 7}};
  atomic_store(&generic, first);
  struct record record_expected = {{9, 9, 9}};
  if (atomic_compare_exchange_strong(&generic, &record_expected, second_record) ||
      record_expected.words[0] != 1 || record_expected.words[1] != 2 ||
      record_expected.words[2] != 3 ||
      !atomic_compare_exchange_strong(&generic, &record_expected, second_record))
    return 27;
  struct record observed = atomic_exchange(&generic, first);
  if (observed.words[0] != 5 || observed.words[1] != 6 || observed.words[2] != 7)
    return 28;
  return 37;
}

int main(void) {
  unsigned result = run();
  printf("WIN95_ATOMICS_%s %u\n", result == 37 ? "OK" : "FAIL", result);
  return (int)result;
}
