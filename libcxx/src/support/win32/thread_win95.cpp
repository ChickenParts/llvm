// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <__thread/support/windows.h>
#include <cerrno>
#include <chrono>
#include <cstdint>
#include <exception>

#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

static_assert(sizeof(void*) == sizeof(LONG), "legacy thread backend requires Win32");

// The original Windows 95 kernel lacks InterlockedCompareExchange.
// The strict i386 target lowers this operation through compiler-rt.
static void* __libcpp_win95_compare_exchange(void* volatile* address,
                                              void* desired, void* expected) {
  __atomic_compare_exchange_n(address, &expected, desired, false,
                              __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
  return expected;
}
extern "C" void __llvm_win95_eh_thread_cleanup();
extern "C" void __llvm_win95_run_thread_dtors();
extern "C" void __llvm_win95_emutls_thread_cleanup();

_LIBCPP_BEGIN_NAMESPACE_STD
_LIBCPP_BEGIN_EXPLICIT_ABI_ANNOTATIONS

namespace {
int last_error() {
  DWORD error = GetLastError();
  return error ? static_cast<int>(error) : EINVAL;
}

void* read_slot(void** slot) { return __atomic_load_n(slot, __ATOMIC_ACQUIRE); }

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

struct unlock_on_exit {
  HANDLE mutex;
  ~unlock_on_exit() {
    if (release_mutex(mutex))
      std::terminate();
  }
};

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

struct thread_record {
  thread_record* next;
  HANDLE handle;
  DWORD id;
};

struct thread_start {
  void* (*function)(void*);
  void* argument;
};

using tls_destructor = void(_LIBCPP_TLS_DESTRUCTOR_CC*)(void*);

struct tls_record {
  tls_record* next;
  DWORD slot;
  tls_destructor destroy;
};

void* registry_mutex;
void* once_mutex;
void* tls_records;
char once_done;
thread_record* thread_records;

void run_tls_destructors() {
  // A destructor can set a value for another key, or repopulate its own key.
  // As in the C thread API, give such destructors at least four passes.
  for (unsigned pass = 0; pass != 4; ++pass) {
    bool did_work = false;
    for (auto* key = static_cast<tls_record*>(read_slot(&tls_records)); key; key = key->next) {
      if (!key->destroy)
        continue;
      if (void* value = TlsGetValue(key->slot)) {
        if (!TlsSetValue(key->slot, nullptr))
          std::terminate();
        key->destroy(value);
        did_work = true;
      }
    }
    if (!did_work)
      return;
  }
}

DWORD WINAPI run_thread(void* argument) {
  auto* start = static_cast<thread_start*>(argument);
  auto function = start->function;
  void* data = start->argument;
  HeapFree(GetProcessHeap(), 0, start);
  void* result = function(data);
  __llvm_win95_run_thread_dtors();
  run_tls_destructors();
  __llvm_win95_eh_thread_cleanup();
  __llvm_win95_emutls_thread_cleanup();
  return static_cast<DWORD>(reinterpret_cast<uintptr_t>(result));
}

int close_thread(HANDLE handle) {
  HANDLE lock = mutex_handle(&registry_mutex);
  if (int error = wait_mutex(lock, INFINITE))
    return error;
  unlock_on_exit guard{lock};
  thread_record** entry = &thread_records;
  while (*entry && (*entry)->handle != handle)
    entry = &(*entry)->next;
  if (!*entry)
    return EINVAL;
  if (!CloseHandle(handle))
    return last_error();
  thread_record* record = *entry;
  *entry = record->next;
  HeapFree(GetProcessHeap(), 0, record);
  return 0;
}
} // namespace

// Called by the SDK only after module destructors and after the module's
// workers have stopped. Release the runtime-owned handles and key records.
extern "C" void __llvm_win95_libcpp_module_cleanup() {
  HANDLE heap = GetProcessHeap();
  while (auto* key = static_cast<tls_record*>(tls_records)) {
    tls_records = key->next;
    if (!TlsFree(key->slot) || !HeapFree(heap, 0, key))
      std::terminate();
  }
  while (thread_records) {
    auto* record = thread_records;
    thread_records = record->next;
    if (!CloseHandle(record->handle) || !HeapFree(heap, 0, record))
      std::terminate();
  }
  if (close_mutex(registry_mutex) || close_mutex(once_mutex))
    std::terminate();
  registry_mutex = once_mutex = nullptr;
}

extern "C" void __llvm_win95_libcpp_thread_cleanup() { run_tls_destructors(); }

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

int __libcpp_execute_once(__libcpp_exec_once_flag* flag, void (*initialize)()) {
  if (read_slot(flag))
    return 0;
  HANDLE lock = mutex_handle(&once_mutex);
  if (int error = wait_mutex(lock, INFINITE))
    return error;
  unlock_on_exit guard{lock};
  if (!read_slot(flag)) {
    initialize();
    __libcpp_win95_compare_exchange(flag, &once_done, nullptr);
  }
  return 0;
}

bool __libcpp_thread_id_equal(__libcpp_thread_id lhs, __libcpp_thread_id rhs) { return lhs == rhs; }

bool __libcpp_thread_id_less(__libcpp_thread_id lhs, __libcpp_thread_id rhs) { return lhs < rhs; }

bool __libcpp_thread_isnull(const __libcpp_thread_t* thread) { return !*thread; }

int __libcpp_thread_create(__libcpp_thread_t* thread, void* (*function)(void*), void* data) {
  HANDLE lock = mutex_handle(&registry_mutex);
  if (int error = wait_mutex(lock, INFINITE))
    return error;
  unlock_on_exit guard{lock};
  HANDLE heap = GetProcessHeap();
  auto* record = static_cast<thread_record*>(HeapAlloc(heap, 0, sizeof(thread_record)));
  auto* start = static_cast<thread_start*>(HeapAlloc(heap, 0, sizeof(thread_start)));
  if (!record || !start) {
    if (record)
      HeapFree(heap, 0, record);
    if (start)
      HeapFree(heap, 0, start);
    return ENOMEM;
  }
  *start = {function, data};
  record->handle = CreateThread(nullptr, 0, run_thread, start, 0, &record->id);
  if (!record->handle) {
    int error = last_error();
    HeapFree(heap, 0, start);
    HeapFree(heap, 0, record);
    return error;
  }
  record->next = thread_records;
  thread_records = record;
  *thread = record->handle;
  return 0;
}

__libcpp_thread_id __libcpp_thread_get_current_id() { return GetCurrentThreadId(); }

__libcpp_thread_id __libcpp_thread_get_id(const __libcpp_thread_t* thread) {
  if (!*thread)
    return 0;
  HANDLE lock = mutex_handle(&registry_mutex);
  if (wait_mutex(lock, INFINITE))
    std::terminate();
  unlock_on_exit guard{lock};
  for (auto* record = thread_records; record; record = record->next)
    if (record->handle == *thread)
      return static_cast<__libcpp_thread_id>(record->id);
  return 0;
}

int __libcpp_thread_join(__libcpp_thread_t* thread) {
  if (WaitForSingleObject(*thread, INFINITE) != WAIT_OBJECT_0)
    return last_error();
  return close_thread(*thread);
}

int __libcpp_thread_detach(__libcpp_thread_t* thread) { return close_thread(*thread); }

void __libcpp_thread_yield() { Sleep(0); }

void __libcpp_thread_sleep_for(const chrono::nanoseconds& duration) {
  auto remaining = chrono::ceil<chrono::milliseconds>(duration).count();
  constexpr DWORD max_delay = INFINITE - 1;
  while (remaining > max_delay) {
    Sleep(max_delay);
    remaining -= max_delay;
  }
  if (remaining > 0)
    Sleep(static_cast<DWORD>(remaining));
}

int __libcpp_tls_create(__libcpp_tls_key* key, tls_destructor destroy) {
  HANDLE heap = GetProcessHeap();
  auto* record = static_cast<tls_record*>(HeapAlloc(heap, 0, sizeof(tls_record)));
  if (!record)
    return ENOMEM;
  record->slot = TlsAlloc();
  if (record->slot == TLS_OUT_OF_INDEXES) {
    int error = last_error();
    HeapFree(heap, 0, record);
    return error;
  }
  record->destroy = destroy;
  // Tags are process-lifetime objects. Publish an immutable list so a
  // destructor can create another key without taking a registry lock.
  void* head = read_slot(&tls_records);
  while (true) {
    record->next = static_cast<tls_record*>(head);
    void* observed = __libcpp_win95_compare_exchange(&tls_records, record, head);
    if (observed == head)
      break;
    head = observed;
  }
  *key = static_cast<__libcpp_tls_key>(reinterpret_cast<uintptr_t>(record));
  return 0;
}

void* __libcpp_tls_get(__libcpp_tls_key key) {
  auto* record = reinterpret_cast<tls_record*>(static_cast<uintptr_t>(key));
  return TlsGetValue(record->slot);
}

int __libcpp_tls_set(__libcpp_tls_key key, void* value) {
  auto* record = reinterpret_cast<tls_record*>(static_cast<uintptr_t>(key));
  return TlsSetValue(record->slot, value) ? 0 : last_error();
}

_LIBCPP_END_EXPLICIT_ABI_ANNOTATIONS
_LIBCPP_END_NAMESPACE_STD
