// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <cstdio>
#include <thread>

thread_local unsigned ThreadValue = 5;

static void read_and_set_thread_value(unsigned *initial, unsigned *updated,
                                      unsigned value) {
  *initial = ThreadValue;
  ThreadValue = value;
  *updated = ThreadValue;
}

int main() {
  ThreadValue = 7;
  unsigned FirstInitial = 0;
  unsigned FirstUpdated = 0;
  unsigned SecondInitial = 0;
  unsigned SecondUpdated = 0;

  std::thread First(read_and_set_thread_value, &FirstInitial, &FirstUpdated,
                    17);
  std::thread Second(read_and_set_thread_value, &SecondInitial, &SecondUpdated,
                     23);
  First.join();
  Second.join();

  if (ThreadValue != 7 || FirstInitial != 5 || FirstUpdated != 17 ||
      SecondInitial != 5 || SecondUpdated != 23)
    return 1;

  std::puts("DOS32 THREAD SDK PASS");
  return 37;
}
