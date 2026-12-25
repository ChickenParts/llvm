// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdexcept>
#include <string>
#include <thread>
#include <vector>
#include <windows.h>

static HANDLE detach_event;
static int constructed;

struct module_lifetime {
  module_lifetime() { constructed = 19; }
  ~module_lifetime() {
    if (detach_event)
      SetEvent(detach_event);
  }
};
static module_lifetime lifetime;

extern "C" __declspec(dllexport) int sdk_cxx_dll_probe(HANDLE event) {
  if (constructed != 19 || !event)
    return 1;
  int result = 0;
  std::thread worker([&] {
    std::vector<int> values{10, 8};
    result = values[0] + values[1];
  });
  worker.join();
  try {
    throw std::runtime_error("module-local");
  } catch (const std::runtime_error &error) {
    if (std::string(error.what()) != "module-local")
      return 2;
  }
  detach_event = event;
  return constructed + result;
}
