// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <atomic>
#include <cstdio>
#include <exception>
#include <thread>

namespace {

std::atomic<unsigned> Phase{0};
bool CorrectA;
bool CorrectB;

int active_exception() {
  try {
    std::rethrow_exception(std::current_exception());
  } catch (int Value) {
    return Value;
  } catch (...) {
    return -1;
  }
}

} // namespace

int main() {
  std::thread A([] {
    try {
      throw 11;
    } catch (int) {
      Phase.store(1);
      while (Phase.load() < 2)
        std::this_thread::yield();
      CorrectA = active_exception() == 11;
      Phase.store(3);
    }
  });
  std::thread B([] {
    while (Phase.load() < 1)
      std::this_thread::yield();
    try {
      throw 22;
    } catch (int) {
      Phase.store(2);
      while (Phase.load() < 3)
        std::this_thread::yield();
      CorrectB = active_exception() == 22;
    }
  });
  A.join();
  B.join();

  if (!CorrectA || !CorrectB) {
    std::puts("DOS32 THREADED EH FAIL");
    return 1;
  }
  std::puts("DOS32 THREADED EH PASS");
  return 0;
}
