// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <mutex>
#include <thread>
#include <utility>

namespace {

constexpr unsigned WorkerCount = 3;
constexpr unsigned Iterations = 48;

std::mutex Gate;
std::condition_variable ReadyCondition;
std::condition_variable StartCondition;
std::condition_variable FinishedCondition;
std::mutex ExitMutex;
std::condition_variable ExitCondition;
std::once_flag Once;
std::atomic<bool> DetachedDone{false};
unsigned ReadyCount;
unsigned FinishedCount;
unsigned StartWorkers;
unsigned ProtectedCount;
unsigned OnceCount;
std::thread::id WorkerIds[WorkerCount];
std::uintptr_t StackAddresses[WorkerCount];

struct WorkerArgument {
  unsigned id;
};

WorkerArgument WorkerArguments[WorkerCount];

void initialize_once() { ++OnceCount; }

void notify_at_exit() {
  std::unique_lock<std::mutex> lock(ExitMutex);
  std::notify_all_at_thread_exit(ExitCondition, std::move(lock));
}

void detached_task() { DetachedDone.store(true, std::memory_order_release); }

void worker(WorkerArgument *argument) {
  const unsigned id = argument->id;
  int stack_marker = static_cast<int>(id);
  WorkerIds[id] = std::this_thread::get_id();
  StackAddresses[id] = reinterpret_cast<std::uintptr_t>(&stack_marker);
  std::call_once(Once, initialize_once);

  {
    std::unique_lock<std::mutex> lock(Gate);
    ++ReadyCount;
    ReadyCondition.notify_one();
    StartCondition.wait(lock, [] { return StartWorkers != 0; });
  }

  for (unsigned i = 0; i < Iterations; ++i) {
    std::lock_guard<std::mutex> lock(Gate);
    ++ProtectedCount;
    if (i == 0)
      std::this_thread::yield();
  }

  {
    std::lock_guard<std::mutex> lock(Gate);
    ++FinishedCount;
    FinishedCondition.notify_one();
  }
}

} // namespace

int main() {
  std::thread::id main_id = std::this_thread::get_id();
  std::thread workers[WorkerCount];
  for (unsigned i = 0; i < WorkerCount; ++i) {
    WorkerArguments[i].id = i;
    workers[i] = std::thread(worker, &WorkerArguments[i]);
  }

  {
    std::unique_lock<std::mutex> lock(Gate);
    ReadyCondition.wait(lock, [] { return ReadyCount == WorkerCount; });
    StartWorkers = 1;
    StartCondition.notify_all();
  }

  {
    std::unique_lock<std::mutex> lock(Gate);
    FinishedCondition.wait(lock, [] { return FinishedCount == WorkerCount; });
  }

  for (std::thread &thread : workers)
    thread.join();

  std::thread exit_worker(notify_at_exit);
  exit_worker.join();
  if (!ExitMutex.try_lock())
    return 14;
  ExitMutex.unlock();

  std::thread detached(detached_task);
  detached.detach();
  while (!DetachedDone.load(std::memory_order_acquire))
    std::this_thread::yield();

  if (ProtectedCount != WorkerCount * Iterations || OnceCount != 1)
    return 11;
  if (WorkerIds[0] == main_id || WorkerIds[0] == WorkerIds[1] ||
      WorkerIds[0] == WorkerIds[2] || WorkerIds[1] == WorkerIds[2])
    return 12;
  if (StackAddresses[0] == StackAddresses[1] ||
      StackAddresses[0] == StackAddresses[2] ||
      StackAddresses[1] == StackAddresses[2])
    return 13;

  std::puts("DOS32 LIBCXX THREADS PASS");
  return 0;
}
