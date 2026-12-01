// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <__thread/support/windows.h>
#include <stdexcept>

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

static std::__libcpp_tls_key key;
static std::__libcpp_exec_once_flag once = _LIBCPP_EXEC_ONCE_INITIALIZER;
static unsigned attempts;
static unsigned initialized;

struct worker_state {
  HANDLE ready;
  HANDLE release;
  std::__libcpp_thread_id id;
  unsigned stage;
  unsigned failures;
};

static void initialize_once() {
  if (++attempts == 1)
    throw std::runtime_error("retry once");
  ++initialized;
}

static void _LIBCPP_TLS_DESTRUCTOR_CC destroy(void *value) {
  auto &state = *static_cast<worker_state *>(value);
  if (std::__libcpp_tls_get(key) || state.id != std::__libcpp_thread_get_current_id())
    ++state.failures;
  // Exercise a destructor that requests another pass.
  if (++state.stage == 1 && std::__libcpp_tls_set(key, value))
    ++state.failures;
}

static __attribute__((noinline)) void check_once(worker_state &state) {
  try {
    if (std::__libcpp_execute_once(&once, initialize_once))
      ++state.failures;
  } catch (const std::runtime_error &) {
    if (std::__libcpp_execute_once(&once, initialize_once))
      ++state.failures;
  }
}

static void *worker(void *argument) {
  auto &state = *static_cast<worker_state *>(argument);
  state.id = std::__libcpp_thread_get_current_id();
  if (!state.id || std::__libcpp_tls_get(key) || std::__libcpp_tls_set(key, &state))
    ++state.failures;
  check_once(state);
  if (!SetEvent(state.ready) ||
      WaitForSingleObject(state.release, INFINITE) != WAIT_OBJECT_0 ||
      std::__libcpp_tls_get(key) != &state)
    ++state.failures;
  return nullptr;
}

int main() {
  if (std::__libcpp_tls_create(&key, destroy))
    return 20;
  HANDLE release = CreateEventA(nullptr, TRUE, FALSE, nullptr);
  worker_state states[2] = {{CreateEventA(nullptr, FALSE, FALSE, nullptr), release, 0, 0, 0},
                            {CreateEventA(nullptr, FALSE, FALSE, nullptr), release, 0, 0, 0}};
  if (!release || !states[0].ready || !states[1].ready)
    return 21;
  std::__libcpp_thread_t threads[2]{};
  for (unsigned i = 0; i != 2; ++i)
    if (std::__libcpp_thread_create(&threads[i], worker, &states[i]))
      ExitProcess(22);
  for (unsigned i = 0; i != 2; ++i) {
    if (WaitForSingleObject(states[i].ready, INFINITE) != WAIT_OBJECT_0 ||
        std::__libcpp_thread_isnull(&threads[i]) ||
        !std::__libcpp_thread_id_equal(std::__libcpp_thread_get_id(&threads[i]), states[i].id))
      ExitProcess(23);
  }
  if (states[0].id == states[1].id || attempts != 2 || initialized != 1 ||
      std::__libcpp_tls_get(key) || !SetEvent(release))
    ExitProcess(24);
  for (unsigned i = 0; i != 2; ++i) {
    if (std::__libcpp_thread_join(&threads[i]) ||
        !CloseHandle(states[i].ready))
      ExitProcess(25);
    if (states[i].stage != 2 || states[i].failures)
      return 26;
  }
  return CloseHandle(release) ? 37 : 27;
}
