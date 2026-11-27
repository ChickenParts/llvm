// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <atomic>
#include <cstdlib>
#include <cstdio>
#include <thread>

#include <dos32/thread_runtime.h>

namespace {

enum class EventKind : unsigned { Construct, Destruct };

struct Event {
  dos32_thread_t Thread;
  unsigned LogicalThread;
  EventKind Kind;
  unsigned Object;
  unsigned LocalValue;
};

constexpr unsigned MaxEvents = 12;
constexpr unsigned EventsPerThread = 4;
Event Events[MaxEvents];
std::atomic<unsigned> EventCount{0};
std::atomic<unsigned> FailureCount{0};
std::atomic<unsigned> MainExitChecked{0};
dos32_thread_t MainThread;
dos32_thread_t WorkerThreads[2];

thread_local unsigned LogicalThread = 0;
thread_local unsigned LocalValue = 7;

void fail() { FailureCount.fetch_add(1, std::memory_order_relaxed); }

void record(EventKind Kind, unsigned Object) {
  unsigned Index = EventCount.fetch_add(1, std::memory_order_relaxed);
  if (Index >= MaxEvents) {
    fail();
    return;
  }
  Events[Index] = {dos32_thread_self(), LogicalThread, Kind, Object, LocalValue};
}

struct Probe {
  unsigned Object;

  explicit Probe(unsigned Value) : Object(Value) {
    record(EventKind::Construct, Object);
  }

  ~Probe() { record(EventKind::Destruct, Object); }
};

thread_local Probe First(1);
thread_local Probe Second(2);

bool lifecycle_is(unsigned Logical, dos32_thread_t Thread,
                  unsigned ExpectedConstructValue,
                  unsigned ExpectedDestructValue) {
  static constexpr EventKind Kinds[EventsPerThread] = {
      EventKind::Construct, EventKind::Construct, EventKind::Destruct,
      EventKind::Destruct};
  static constexpr unsigned Objects[EventsPerThread] = {1, 2, 2, 1};
  unsigned Seen = 0;
  unsigned Count = EventCount.load(std::memory_order_relaxed);
  if (Count > MaxEvents)
    return false;
  for (unsigned Index = 0; Index != Count; ++Index) {
    const Event &Current = Events[Index];
    if (Current.LogicalThread != Logical)
      continue;
    if (Seen == EventsPerThread || Current.Thread != Thread ||
        Current.Kind != Kinds[Seen] || Current.Object != Objects[Seen] ||
        Current.LocalValue != (Seen < 2 ? ExpectedConstructValue
                                        : ExpectedDestructValue))
      return false;
    ++Seen;
  }
  return Seen == EventsPerThread;
}

void check_main_exit() {
  bool Good = lifecycle_is(0, MainThread, 7, 17);
  if (!Good)
    fail();
  MainExitChecked.store(Good ? 1 : 0, std::memory_order_relaxed);
}

void worker(unsigned Logical, unsigned Value) {
  WorkerThreads[Logical - 1] = dos32_thread_self();
  if (WorkerThreads[Logical - 1] == MainThread)
    fail();

  LogicalThread = Logical;
  if (LocalValue != 7)
    fail();
  LocalValue = Value;
  std::this_thread::yield();
  if (LocalValue != Value)
    fail();

  if (First.Object != 1 || Second.Object != 2)
    fail();
  std::this_thread::yield();
  if (LocalValue != Value)
    fail();
}

struct EarlyTlsTouch {
  EarlyTlsTouch() {
    MainThread = dos32_thread_self();
    if (LogicalThread != 0 || LocalValue != 7 || First.Object != 1 ||
        Second.Object != 2)
      fail();
  }
};

// First-use TLS before later globals register their destructors. This catches
// main-thread TLS cleanup that relies only on a lazily registered atexit hook.
EarlyTlsTouch EarlyTouch;

struct LaterGlobalCheck {
  ~LaterGlobalCheck() {
    bool Good = MainExitChecked.load(std::memory_order_relaxed) == 1 &&
                lifecycle_is(0, MainThread, 7, 17);
    if (!Good)
      fail();
  }
};

LaterGlobalCheck Later;

struct FinalCheck {
  ~FinalCheck() {
    bool Good = MainExitChecked.load(std::memory_order_relaxed) == 1 &&
                FailureCount.load(std::memory_order_relaxed) == 0 &&
                lifecycle_is(0, MainThread, 7, 17) &&
                lifecycle_is(1, WorkerThreads[0], 101, 101) &&
                lifecycle_is(2, WorkerThreads[1], 202, 202);
    std::puts(Good ? "DOS32 TLS PASS" : "DOS32 TLS FAIL");
  }
};

FinalCheck Final;

} // namespace

int main(int Argc, char **Argv) {
  if (MainThread != dos32_thread_self())
    fail();
  if (std::atexit(check_main_exit) != 0)
    return 1;

  LogicalThread = 0;
  if (LocalValue != 7)
    fail();
  LocalValue = 17;
  if (First.Object != 1 || Second.Object != 2)
    fail();

  std::thread FirstWorker(worker, 1, 101);
  std::thread SecondWorker(worker, 2, 202);
  FirstWorker.join();
  SecondWorker.join();

  if (LocalValue != 17 ||
      !lifecycle_is(1, WorkerThreads[0], 101, 101) ||
      !lifecycle_is(2, WorkerThreads[1], 202, 202) ||
      WorkerThreads[0] == WorkerThreads[1])
    fail();

  if (FailureCount.load(std::memory_order_relaxed) != 0)
    return 1;
  if (Argc > 1 && Argv[1][0] == 'e')
    std::exit(37);
  return FailureCount.load(std::memory_order_relaxed) == 0 ? 37 : 1;
}
