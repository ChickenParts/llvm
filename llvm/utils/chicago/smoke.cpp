//===-- smoke.cpp - Chicago bootstrap runtime acceptance ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <new>
#include <string>
#include <vector>

extern "C" int __cdecl __ms_vsnprintf(char *, size_t, const char *, va_list);
extern "C" __declspec(dllimport) void __stdcall ExitProcess(unsigned)
    __attribute__((noreturn));

static unsigned order;

struct Global {
  Global() { order = 3; }
  ~Global() {
    if (order != 321)
      ExitProcess(48);
    std::fputs("CHICAGO_RUNTIME_CLEANUP\n", stderr);
  }
};

static Global global;

static void first() { order = order * 10 + 1; }
static void second() { order = order * 10 + 2; }

static int format(char *buffer, size_t size, const char *pattern, ...) {
  va_list args;
  va_start(args, pattern);
  int length = __ms_vsnprintf(buffer, size, pattern, args);
  va_end(args);
  return length;
}

int main(int argc, char **argv) {
  if (argc < 1 || argv[0][0] == '\0' || order != 3)
    ExitProcess(38);
  if (std::atexit(first) || std::atexit(second))
    ExitProcess(39);
  {
    std::vector<std::string> words;
    words.emplace_back(37, 'Q');
    words.back().append("-i386");
    if (words.size() != 1 || words.front().size() != 42 ||
        !words.front().ends_with("-i386") ||
        std::stoll("4294967297") != 4294967297LL)
      ExitProcess(40);
  }
  void *aligned = ::operator new(17, std::align_val_t{64});
  if (!aligned || reinterpret_cast<uintptr_t>(aligned) % 64)
    ExitProcess(41);
  static_cast<volatile char *>(aligned)[16] = 'Q';
  ::operator delete(aligned, std::align_val_t{64});

  char buffer[5];
  if (format(buffer, sizeof(buffer), "%d:%.1f", 17, 1.5) != 6 ||
      std::string(buffer) != "17:1")
    ExitProcess(42);
  if (std::fputs("CHICAGO_RUNTIME_MAIN\n", stdout) < 0)
    ExitProcess(43);
  if (argc > 1)
    std::exit(37);
  return 37;
}
