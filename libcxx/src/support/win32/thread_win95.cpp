// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <__thread/support/windows.h>
#include <cerrno>
#include <chrono>
#include <exception>

#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

static_assert(sizeof(void*) == sizeof(LONG), "legacy thread backend requires Win32");

// Use the kernel import. The compiler intrinsic may emit CMPXCHG on i386.
extern "C" __declspec(dllimport) void* WINAPI
__libcpp_win95_compare_exchange(void* volatile*, void*, void*)
    __asm__("_InterlockedCompareExchange@12");

_LIBCPP_BEGIN_NAMESPACE_STD
_LIBCPP_BEGIN_EXPLICIT_ABI_ANNOTATIONS

namespace {
int last_error() {
  DWORD error = GetLastError();
  return error ? static_cast<int>(error) : EINVAL;
}

void* read_slot(void** slot) { return __libcpp_win95_compare_exchange(slot, nullptr, nullptr); }

HANDLE mutex_handle(void** slot) {
  if (void* current = read_slot(slot))
    return current;

  HANDLE created = CreateMutexA(nullptr, FALSE, nullptr);
  if (!created)
    return nullptr;
  if (void* current = __libcpp_win95_compare_exchange(slot, created, nullptr)) {
    CloseHandle(created);
    return current;
  }
  return created;
}

int wait_mutex(HANDLE mutex, DWORD milliseconds) {
  if (!mutex)
    return last_error();
  switch (WaitForSingleObject(mutex, milliseconds)) {
  case WAIT_OBJECT_0:
  case WAIT_ABANDONED:
    return 0;
  case WAIT_TIMEOUT:
    return EBUSY;
  default:
    return last_error();
  }
}

int release_mutex(HANDLE mutex) { return mutex && ReleaseMutex(mutex) ? 0 : last_error(); }

int close_mutex(HANDLE mutex) { return !mutex || CloseHandle(mutex) ? 0 : last_error(); }

struct waiter {
  waiter* next;
  HANDLE event;
  bool notified;
};

struct condition_state {
  HANDLE lock;
  waiter* head;
};

condition_state* condition(__libcpp_condvar_t* cv) {
  if (auto* current = static_cast<condition_state*>(read_slot(cv)))
    return current;

  HANDLE heap = GetProcessHeap();
  auto* created = static_cast<condition_state*>(HeapAlloc(heap, HEAP_ZERO_MEMORY, sizeof(condition_state)));
  if (!created)
    return nullptr;
  created->lock = CreateMutexA(nullptr, FALSE, nullptr);
  if (!created->lock) {
    HeapFree(heap, 0, created);
    return nullptr;
  }
  if (auto* current = static_cast<condition_state*>(__libcpp_win95_compare_exchange(cv, created, nullptr))) {
    CloseHandle(created->lock);
    HeapFree(heap, 0, created);
    return current;
  }
  return created;
}

void remove_waiter(condition_state& cv, waiter& waiting) {
  waiter** entry = &cv.head;
  while (*entry != &waiting)
    entry = &(*entry)->next;
  *entry = waiting.next;
}

int notify(__libcpp_condvar_t* cv, bool all) {
  auto* state = static_cast<condition_state*>(read_slot(cv));
  if (!state)
    return 0;
  if (int error = wait_mutex(state->lock, INFINITE))
    return error;
  int error = 0;
  do {
    waiter* waiting = state->head;
    if (!waiting)
      break;
    if (!SetEvent(waiting->event)) {
      error = last_error();
      break;
    }
    waiting->notified = true;
    state->head = waiting->next;
  } while (all);
  int unlock_error = release_mutex(state->lock);
  return error ? error : unlock_error;
}

int wait_condition(__libcpp_condvar_t* cv, __libcpp_mutex_t* mutex, DWORD milliseconds) {
  auto* state = condition(cv);
  if (!state)
    return ENOMEM;
  HANDLE event = CreateEventA(nullptr, FALSE, FALSE, nullptr);
  if (!event)
    return last_error();
  int error = wait_mutex(state->lock, INFINITE);
  if (error) {
    CloseHandle(event);
    return error;
  }

  // Register before releasing the caller's mutex. The queue lock also
  // arbitrates notifications racing with a wait that has just timed out.
  waiter waiting{state->head, event, false};
  state->head = &waiting;
  if ((error = __libcpp_mutex_unlock(mutex))) {
    remove_waiter(*state, waiting);
    release_mutex(state->lock);
    CloseHandle(event);
    return error;
  }
  if (release_mutex(state->lock))
    std::terminate();

  DWORD result = WaitForSingleObject(event, milliseconds);
  error = result == WAIT_TIMEOUT ? ETIMEDOUT : result == WAIT_OBJECT_0 ? 0 : last_error();
  if (wait_mutex(state->lock, INFINITE))
    std::terminate();
  if (!waiting.notified)
    remove_waiter(*state, waiting);
  else if (error == ETIMEDOUT)
    error = 0;
  if (release_mutex(state->lock))
    std::terminate();
  CloseHandle(event);

  int relock_error = __libcpp_mutex_lock(mutex);
  return relock_error ? relock_error : error;
}
} // namespace

int __libcpp_recursive_mutex_init(__libcpp_recursive_mutex_t* mutex) {
  (*mutex)[0] = nullptr;
  return mutex_handle(&(*mutex)[0]) ? 0 : last_error();
}

int __libcpp_recursive_mutex_lock(__libcpp_recursive_mutex_t* mutex) {
  return wait_mutex((*mutex)[0], INFINITE);
}

bool __libcpp_recursive_mutex_trylock(__libcpp_recursive_mutex_t* mutex) {
  return wait_mutex((*mutex)[0], 0) == 0;
}

int __libcpp_recursive_mutex_unlock(__libcpp_recursive_mutex_t* mutex) {
  return release_mutex((*mutex)[0]);
}

int __libcpp_recursive_mutex_destroy(__libcpp_recursive_mutex_t* mutex) {
  return close_mutex((*mutex)[0]);
}

int __libcpp_mutex_lock(__libcpp_mutex_t* mutex) {
  return wait_mutex(mutex_handle(mutex), INFINITE);
}

bool __libcpp_mutex_trylock(__libcpp_mutex_t* mutex) {
  return wait_mutex(mutex_handle(mutex), 0) == 0;
}

int __libcpp_mutex_unlock(__libcpp_mutex_t* mutex) {
  return release_mutex(read_slot(mutex));
}

int __libcpp_mutex_destroy(__libcpp_mutex_t* mutex) {
  return close_mutex(read_slot(mutex));
}

int __libcpp_condvar_signal(__libcpp_condvar_t* cv) { return notify(cv, false); }

int __libcpp_condvar_broadcast(__libcpp_condvar_t* cv) { return notify(cv, true); }

int __libcpp_condvar_wait(__libcpp_condvar_t* cv, __libcpp_mutex_t* mutex) {
  return wait_condition(cv, mutex, INFINITE);
}

int __libcpp_condvar_timedwait(__libcpp_condvar_t* cv, __libcpp_mutex_t* mutex, __libcpp_timespec_t* time) {
  using namespace chrono;
  auto deadline = system_clock::time_point(
      duration_cast<system_clock::duration>(seconds(time->tv_sec) + nanoseconds(time->tv_nsec)));
  auto delay = ceil<milliseconds>(deadline - system_clock::now()).count();
  return wait_condition(cv, mutex, delay <= 0 ? 0 : delay >= INFINITE ? INFINITE - 1 : static_cast<DWORD>(delay));
}

int __libcpp_condvar_destroy(__libcpp_condvar_t* cv) {
  auto* state = static_cast<condition_state*>(read_slot(cv));
  if (!state)
    return 0;
  if (state->head)
    return EBUSY;
  if (int error = close_mutex(state->lock))
    return error;
  return HeapFree(GetProcessHeap(), 0, state) ? 0 : last_error();
}

_LIBCPP_END_EXPLICIT_ABI_ANNOTATIONS
_LIBCPP_END_NAMESPACE_STD
