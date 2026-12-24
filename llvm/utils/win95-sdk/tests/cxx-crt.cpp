// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int initialized;

struct startup_probe {
  startup_probe() { initialized = 1; }
  ~startup_probe() { puts_marker(); }
  static void puts_marker() { printf("WIN95_CXX_DESTRUCTOR\n"); }
};

static startup_probe probe;

int main() {
  if (initialized != 1)
    return 1;
  for (size_t alignment = 1; alignment <= 4096; alignment *= 2) {
    auto *memory = static_cast<unsigned char *>(_aligned_malloc(37, alignment));
    if (!memory || reinterpret_cast<uintptr_t>(memory) % alignment != 0)
      return 2;
    memset(memory, 0x5a, 37);
    for (unsigned i = 0; i < 37; ++i)
      if (memory[i] != 0x5a)
        return 3;
    _aligned_free(memory);
  }
  _aligned_free(nullptr);
  errno = 0;
  if (_aligned_malloc(1, 3) || errno != EINVAL)
    return 4;
  errno = 0;
  if (_aligned_malloc(SIZE_MAX, 64) || errno != ENOMEM)
    return 5;
  printf("WIN95_CXX_CRT_OK 37\n");
  return 37;
}
