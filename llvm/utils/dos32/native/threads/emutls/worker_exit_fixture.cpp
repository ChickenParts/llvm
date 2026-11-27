// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <thread>

#include <dos32/thread_runtime.h>

namespace {

struct Event {
  dos32_thread_t Thread;
  unsigned LogicalThread;
  unsigned Object;
  unsigned LocalValue;
};

Event Events[2];
std::atomic<unsigned> EventCount{0};
std::atomic<unsigned> FailureCount{0};
dos32_thread_t MainThread;
dos32_thread_t WorkerThread;

thread_local unsigned LogicalThread = 0;
thread_local unsigned LocalValue = 7;

void fail() { FailureCount.fetch_add(1, std::memory_order_relaxed); }

struct Probe {
  unsigned Object;

  explicit Probe(unsigned Value) : Object(Value) {}

  ~Probe() {
    unsigned Index = EventCount.fetch_add(1, std::memory_order_relaxed);
    if (Index >= 2) {
      fail();
      return;
    }
    Events[Index] = {dos32_thread_self(), LogicalThread, Object, LocalValue};
  }
};

thread_local Probe First(1);
thread_local Probe Second(2);

struct ExitCheck {
  ~ExitCheck() {
    bool Good = WorkerThread != 0 && WorkerThread != MainThread &&
                EventCount.load(std::memory_order_relaxed) == 2 &&
                Events[0].Thread == WorkerThread &&
                Events[0].LogicalThread == 1 && Events[0].Object == 2 &&
                Events[0].LocalValue == 202 &&
                Events[1].Thread == WorkerThread &&
                Events[1].LogicalThread == 1 && Events[1].Object == 1 &&
                Events[1].LocalValue == 202 &&
                FailureCount.load(std::memory_order_relaxed) == 0;
    std::puts(Good ? "DOS32 TLS WORKER EXIT PASS"
                   : "DOS32 TLS WORKER EXIT FAIL");
  }
};

ExitCheck Check;

void exit_from_worker() {
  WorkerThread = dos32_thread_self();
  LogicalThread = 1;
  if (WorkerThread == MainThread || LocalValue != 7)
    fail();
  LocalValue = 202;
  if (First.Object != 1 || Second.Object != 2)
    fail();
  std::exit(37);
}

} // namespace

int main() {
  MainThread = dos32_thread_self();
  LogicalThread = 0;
  if (LocalValue != 7 || First.Object != 1 || Second.Object != 2)
    fail();
  LocalValue = 17;

  std::thread Worker(exit_from_worker);
  Worker.join();
  return 1;
}
