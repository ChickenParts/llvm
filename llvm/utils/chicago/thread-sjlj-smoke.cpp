// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

// Verify that concurrent exceptions unwind only the originating thread.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdexcept>

extern "C" void *__cxa_get_globals();
#ifdef CHICAGO_THREAD_EH_CLEANUP
extern "C" void *__cxa_get_globals_fast();
extern "C" void __llvm_chicago_eh_thread_cleanup();
#endif

struct worker {
  HANDLE ready;
  HANDLE release;
  const char *message;
  void *globals;
  unsigned cleanup_count;
  bool isolated;
};

struct cleanup {
  unsigned &count;
  ~cleanup() { ++count; }
};

__attribute__((noinline)) static void throw_in_worker(worker &state) {
  cleanup guard{state.cleanup_count};
  state.globals = __cxa_get_globals();
  if (!SetEvent(state.ready) ||
      WaitForSingleObject(state.release, INFINITE) != WAIT_OBJECT_0)
    return;
  if (state.isolated)
    throw std::runtime_error(state.message);
}

__attribute__((noinline)) static DWORD run_worker(worker &state) {
  try {
    throw_in_worker(state);
  } catch (const std::runtime_error &error) {
    return state.cleanup_count == 1 && error.what()[0] == state.message[0]
               ? 0
               : 10;
  }
  return 11;
}

static DWORD WINAPI check_worker(void *argument) {
  DWORD code = run_worker(*static_cast<worker *>(argument));
#ifdef CHICAGO_THREAD_EH_CLEANUP
  __llvm_chicago_eh_thread_cleanup();
  if (__cxa_get_globals_fast())
    return 12;
#endif
  return code;
}

int main() {
  void *main_globals = __cxa_get_globals();
  HANDLE release = CreateEventA(nullptr, TRUE, FALSE, nullptr);
  if (!release)
    return 20;
  worker first{CreateEventA(nullptr, FALSE, FALSE, nullptr), release,
               "first worker", nullptr, 0, false};
  worker second{CreateEventA(nullptr, FALSE, FALSE, nullptr), release,
                "second worker", nullptr, 0, false};
  if (!first.ready || !second.ready)
    return 21;
  HANDLE threads[2] = {CreateThread(nullptr, 0, check_worker, &first, 0, nullptr),
                       CreateThread(nullptr, 0, check_worker, &second, 0, nullptr)};
  if (!threads[0] || !threads[1])
    return 22;
  if (WaitForSingleObject(first.ready, INFINITE) != WAIT_OBJECT_0 ||
      WaitForSingleObject(second.ready, INFINITE) != WAIT_OBJECT_0)
    return 23;
  const bool isolated = main_globals && first.globals && second.globals &&
                        first.globals != main_globals &&
                        second.globals != main_globals &&
                        first.globals != second.globals;
  // With the threadless runtime, the SJLJ list itself may already cross
  // threads. End the process without resuming either thread in that case.
  if (!isolated)
    ExitProcess(24);
  first.isolated = second.isolated = true;
  if (!SetEvent(release))
    return 25;
  for (HANDLE thread : threads) {
    DWORD code;
    if (WaitForSingleObject(thread, INFINITE) != WAIT_OBJECT_0 ||
        !GetExitCodeThread(thread, &code))
      return 26;
    if (code)
      return static_cast<int>(code);
    if (!CloseHandle(thread))
      return 27;
  }
  if (!CloseHandle(first.ready) || !CloseHandle(second.ready) ||
      !CloseHandle(release))
    return 28;
  return 37;
}
