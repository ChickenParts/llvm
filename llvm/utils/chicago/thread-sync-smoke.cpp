// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <__thread/support/windows.h>
#include <cerrno>

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

struct shared_state {
  std::__libcpp_mutex_t mutex = _LIBCPP_MUTEX_INITIALIZER;
  std::__libcpp_condvar_t condition = _LIBCPP_CONDVAR_INITIALIZER;
  HANDLE ready;
  HANDLE progress;
  unsigned waiting = 0;
  unsigned permits = 0;
  unsigned finished = 0;
};

static DWORD WINAPI worker(void *argument) {
  auto &state = *static_cast<shared_state *>(argument);
  if (std::__libcpp_mutex_lock(&state.mutex))
    return 10;
  if (++state.waiting == 2 && !SetEvent(state.ready))
    return 11;
  while (!state.permits)
    if (std::__libcpp_condvar_wait(&state.condition, &state.mutex))
      return 12;
  --state.permits;
  ++state.finished;
  if (!SetEvent(state.progress))
    return 13;
  return std::__libcpp_mutex_unlock(&state.mutex) ? 14 : 0;
}

int main() {
  std::__libcpp_recursive_mutex_t recursive;
  if (std::__libcpp_recursive_mutex_init(&recursive) ||
      std::__libcpp_recursive_mutex_lock(&recursive) ||
      !std::__libcpp_recursive_mutex_trylock(&recursive) ||
      std::__libcpp_recursive_mutex_unlock(&recursive) ||
      std::__libcpp_recursive_mutex_unlock(&recursive) ||
      std::__libcpp_recursive_mutex_destroy(&recursive))
    return 20;

  shared_state state;
  state.ready = CreateEventA(nullptr, FALSE, FALSE, nullptr);
  state.progress = CreateEventA(nullptr, FALSE, FALSE, nullptr);
  if (!state.ready || !state.progress)
    return 21;
  HANDLE threads[2] = {CreateThread(nullptr, 0, worker, &state, 0, nullptr),
                       CreateThread(nullptr, 0, worker, &state, 0, nullptr)};
  if (!threads[0] || !threads[1])
    ExitProcess(22);
  if (WaitForSingleObject(state.ready, INFINITE) != WAIT_OBJECT_0 ||
      std::__libcpp_mutex_lock(&state.mutex))
    ExitProcess(23);
  ++state.permits;
  if (std::__libcpp_condvar_signal(&state.condition) ||
      std::__libcpp_mutex_unlock(&state.mutex))
    ExitProcess(24);
  if (WaitForSingleObject(state.progress, INFINITE) != WAIT_OBJECT_0 ||
      std::__libcpp_mutex_lock(&state.mutex))
    ExitProcess(25);
  if (state.finished != 1 || state.permits)
    ExitProcess(26);
  ++state.permits;
  if (std::__libcpp_condvar_broadcast(&state.condition) ||
      std::__libcpp_mutex_unlock(&state.mutex))
    ExitProcess(27);
  for (HANDLE thread : threads) {
    DWORD result;
    if (WaitForSingleObject(thread, INFINITE) != WAIT_OBJECT_0 ||
        !GetExitCodeThread(thread, &result) || !CloseHandle(thread))
      ExitProcess(28);
    if (result)
      ExitProcess(result);
  }
  if (state.finished != 2 || !std::__libcpp_mutex_trylock(&state.mutex))
    return 29;
  std::__libcpp_timespec_t past{0, 0};
  if (std::__libcpp_condvar_timedwait(&state.condition, &state.mutex, &past) != ETIMEDOUT ||
      std::__libcpp_mutex_unlock(&state.mutex))
    return 30;
  if (std::__libcpp_condvar_destroy(&state.condition) ||
      std::__libcpp_mutex_destroy(&state.mutex) ||
      !CloseHandle(state.ready) || !CloseHandle(state.progress))
    return 31;
  return 37;
}
