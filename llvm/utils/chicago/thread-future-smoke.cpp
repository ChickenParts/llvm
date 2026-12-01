// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <atomic>
#include <condition_variable>
#include <exception>
#include <future>
#include <mutex>
#include <stdexcept>
#include <thread>

int main() {
  std::mutex mutex;
  std::condition_variable cv;
  std::once_flag once;
  std::promise<unsigned> value;
  std::promise<unsigned> failure;
  auto result = value.get_future();
  auto exception = failure.get_future();
  std::atomic<unsigned> total{0};
  unsigned ready = 0;
  unsigned initialized = 0;
  bool go = false;

  if (total.is_lock_free())
    return 20;
  auto wait_for_start = [&] {
    std::call_once(once, [&] { ++initialized; });
    std::unique_lock<std::mutex> lock(mutex);
    ++ready;
    cv.notify_all();
    cv.wait(lock, [&] { return go; });
    lock.unlock();
    for (unsigned i = 0; i != 300; ++i)
      total.fetch_add(1, std::memory_order_relaxed);
  };

  std::thread first([&] {
    wait_for_start();
    value.set_value(0x386);
  });
  std::thread second([&] {
    wait_for_start();
    try {
      throw std::runtime_error("386 future exception");
    } catch (...) {
      failure.set_exception(std::current_exception());
    }
  });
  {
    std::unique_lock<std::mutex> lock(mutex);
    cv.wait(lock, [&] { return ready == 2; });
    go = true;
    cv.notify_all();
  }
  first.join();
  second.join();
  if (initialized != 1 || total.load() != 600 || result.get() != 0x386)
    return 21;

  try {
    (void)exception.get();
  } catch (const std::runtime_error &error) {
    return error.what()[0] == '3' ? 37 : 22;
  }
  return 23;
}
