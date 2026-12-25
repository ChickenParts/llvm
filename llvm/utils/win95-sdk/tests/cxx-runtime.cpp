// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <future>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <mutex>
#include <new>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

struct base {
  virtual ~base() = default;
};
struct derived : base {};
struct cleanup {
  int &count;
  ~cleanup() { ++count; }
};

[[gnu::noinline]] static void throw_across_frame(int &count) {
  cleanup guard{count};
  throw std::runtime_error("Win95");
}

static std::atomic<int> count;
static std::mutex mutex;
static std::condition_variable changed;
static std::once_flag once;
static int initialized;
static std::atomic<int> tls_destroyed;
static std::atomic<int> local_constructed;

struct thread_local_probe {
  int value = 0;
  ~thread_local_probe() { ++tls_destroyed; }
};
static thread_local thread_local_probe thread_probe;

struct local_probe {
  local_probe() { ++local_constructed; }
};

static void initialize_local() {
  static local_probe object;
  (void)object;
}

struct main_exit_probe {
  ~main_exit_probe() {
    if (tls_destroyed != 3)
      std::abort();
    std::printf("WIN95_CXX_TLS_CLEANUP_OK\n");
  }
};
static main_exit_probe exit_probe;

static void initialize() {
  std::call_once(once, [] { initialized = 19; });
}

int main() {
  // The original MSVCRT40 heap may align allocations to only four bytes.
  // Exercise several slab and small allocations before returning any to it.
  void *allocations[128];
  for (std::size_t i = 0; i < 128; ++i) {
    allocations[i] = i % 2 ? ::operator new(4096 + i)
                            : ::operator new(i + 1, std::nothrow);
    if (!allocations[i] || reinterpret_cast<std::uintptr_t>(allocations[i]) %
                               __STDCPP_DEFAULT_NEW_ALIGNMENT__)
      return 14;
  }
  for (void *allocation : allocations)
    ::operator delete(allocation);

  thread_probe.value = 33;
  std::vector<int> values{1, 2, 3, 4};
  std::string text = std::to_string(values.back());
  derived instance;
  base *base_pointer = &instance;
  if (text != "4" || dynamic_cast<derived *>(base_pointer) != &instance)
    return 1;

  std::ostringstream stream;
  stream << std::fixed << std::setprecision(2) << 12.5 << ' ' << 37;
  if (stream.str() != "12.50 37")
    return 8;
  std::istringstream input(stream.str());
  double number = 0;
  int integer = 0;
  if (!(input >> number >> integer) || number != 12.5 || integer != 37)
    return 9;
  std::wostringstream wide;
  wide << 37;
  if (wide.str() != L"37")
    return 10;
  // Use a disposable relative file in the test's working directory.
  const char *file = "CXXIO.TST";
  {
    std::ofstream output(file, std::ios::binary | std::ios::trunc);
    if (!(output << "Win95"))
      return 11;
  }
  {
    std::ifstream storage(file, std::ios::binary);
    std::string contents;
    if (!(storage >> contents) || contents != "Win95")
      return 12;
  }
  if (std::remove(file))
    return 13;

  int cleaned = 0;
  try {
    throw_across_frame(cleaned);
    return 2;
  } catch (const std::runtime_error &error) {
    if (std::string(error.what()) != "Win95" || cleaned != 1)
      return 3;
  }

  std::promise<int> value_promise, exception_promise;
  auto value = value_promise.get_future();
  auto exception = exception_promise.get_future();
  std::thread first([&] {
    initialize();
    initialize_local();
    thread_probe.value = 11;
    std::unique_lock lock(mutex);
    ++count;
    changed.notify_all();
    changed.wait(lock, [] { return count.load() == 2; });
    value_promise.set_value(thread_probe.value == 11 ? initialized + 18 : 0);
  });
  std::thread second([&] {
    initialize();
    initialize_local();
    if (thread_probe.value != 0)
      std::abort();
    thread_probe.value = 22;
    {
      std::unique_lock lock(mutex);
      changed.wait(lock, [] { return count.load() == 1; });
      ++count;
      changed.notify_all();
    }
    try {
      int inner = 0;
      throw_across_frame(inner);
    } catch (...) {
      exception_promise.set_exception(std::current_exception());
    }
  });
  first.join();
  second.join();
  if (value.get() != 37 || count != 2 || tls_destroyed != 2 ||
      local_constructed != 1 || thread_probe.value != 33)
    return 4;
  try {
    (void)exception.get();
    return 5;
  } catch (const std::runtime_error &error) {
    if (std::string(error.what()) != "Win95")
      return 6;
  }
  auto now = std::chrono::steady_clock::now();
  std::this_thread::sleep_for(std::chrono::milliseconds(10));
  if (std::chrono::steady_clock::now() < now)
    return 7;
  std::cout << "WIN95_CXX_RUNTIME_OK 37\n";
  return 37;
}
