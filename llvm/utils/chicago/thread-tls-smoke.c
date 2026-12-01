// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

// Exercise the legacy TLS and synchronization primitives before running C++
// code on more than one thread. Exit 37 means all checks passed.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

struct worker {
  DWORD slot;
  HANDLE ready;
  HANDLE release;
  unsigned marker;
};

static DWORD WINAPI check_worker(void *argument) {
  struct worker *worker = argument;
  unsigned marker = worker->marker;
  DWORD code = 0;

  SetLastError(ERROR_INVALID_PARAMETER);
  if (TlsGetValue(worker->slot) || GetLastError() != ERROR_SUCCESS)
    code = 10;
  else if (!TlsSetValue(worker->slot, &marker))
    code = 11;
  if (!SetEvent(worker->ready))
    return 12;
  if (WaitForSingleObject(worker->release, INFINITE) != WAIT_OBJECT_0)
    return 13;
  if (code)
    return code;
  if (TlsGetValue(worker->slot) != &marker || marker != worker->marker)
    return 14;
  return TlsSetValue(worker->slot, NULL) ? 0 : 15;
}

static unsigned run(void) {
  DWORD slot = TlsAlloc();
  if (slot == TLS_OUT_OF_INDEXES)
    return 20;
  unsigned marker = 0x3693;
  if (!TlsSetValue(slot, &marker))
    return 21;
  HANDLE release = CreateEventA(NULL, TRUE, FALSE, NULL);
  if (!release)
    return 22;
  struct worker first = {slot, CreateEventA(NULL, FALSE, FALSE, NULL),
                         release, 0x1133};
  struct worker second = {slot, CreateEventA(NULL, FALSE, FALSE, NULL),
                          release, 0x2266};
  if (!first.ready || !second.ready)
    return 23;
  HANDLE threads[2];
  threads[0] = CreateThread(NULL, 0, check_worker, &first, 0, NULL);
  threads[1] = CreateThread(NULL, 0, check_worker, &second, 0, NULL);
  if (!threads[0] || !threads[1])
    return 24;
  if (WaitForSingleObject(first.ready, INFINITE) != WAIT_OBJECT_0 ||
      WaitForSingleObject(second.ready, INFINITE) != WAIT_OBJECT_0)
    return 25;
  if (TlsGetValue(slot) != &marker)
    return 26;
  if (!SetEvent(release))
    return 27;
  for (unsigned i = 0; i != 2; ++i) {
    DWORD worker_result;
    if (WaitForSingleObject(threads[i], INFINITE) != WAIT_OBJECT_0 ||
        !GetExitCodeThread(threads[i], &worker_result))
      return 28;
    if (worker_result)
      return worker_result;
    if (!CloseHandle(threads[i]))
      return 29;
  }
  if (TlsGetValue(slot) != &marker || !TlsFree(slot))
    return 30;
  if (!CloseHandle(release) || !CloseHandle(first.ready) ||
      !CloseHandle(second.ready))
    return 31;
  return 37;
}

__declspec(noreturn) void entry(void) { ExitProcess(run()); }
