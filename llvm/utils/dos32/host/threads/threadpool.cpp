// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "llvm/Support/ThreadPool.h"
#include "llvm/Support/Threading.h"

#include <condition_variable>
#include <cstdio>
#include <mutex>
#include <thread>

#if LLVM_ENABLE_THREADS && defined(LLVM_ON_DOS) && LLVM_SUPPORTS_STD_THREADS
static_assert(LLVM_THREADING_USE_STD_CALL_ONCE == 1,
              "DOS task switching requires the standard call_once path");
#endif

static llvm::once_flag OnceFlag;
static unsigned OnceCalls;

static void initialize_once() {
  ++OnceCalls;
  std::this_thread::yield();
}

int main() {
  llvm::ThreadPoolStrategy Strategy;
  Strategy.ThreadsRequested = 2;
  Strategy.Limit = false;
  if (Strategy.compute_thread_count() != 2)
    return 1;

  llvm::StdThreadPool Pool(Strategy);
  if (Pool.getMaxConcurrency() != 2)
    return 2;

  std::mutex Mutex;
  std::condition_variable Condition;
  unsigned Started = 0;
  uint64_t WorkerIDs[2] = {};
  for (unsigned I = 0; I != 2; ++I) {
    Pool.async([&, I] {
      {
        std::lock_guard<std::mutex> Lock(Mutex);
        WorkerIDs[I] = llvm::get_threadid();
        ++Started;
      }
      Condition.notify_all();

      std::unique_lock<std::mutex> Lock(Mutex);
      Condition.wait(Lock, [&] { return Started == 2; });

      llvm::call_once(OnceFlag, initialize_once);
    });
  }
  Pool.wait();

  if (Started != 2 || WorkerIDs[0] == 0 || WorkerIDs[1] == 0 ||
      WorkerIDs[0] == WorkerIDs[1])
    return 3;
  if (OnceCalls != 1)
    return 4;

  std::puts("DOS32 LLVM THREADPOOL PASS");
  return 37;
}
