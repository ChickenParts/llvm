//===-- sdk-smoke.c - C23 Windows 95 SDK smoke test ----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

constexpr uint32_t expected_status = UINT32_C(37);

int main(int argc, char **argv) {
  (void)argv;
  printf("Windows 95 SDK C23 startup smoke: %u\n",
         (unsigned)expected_status);
  fflush(stdout);
  if (argc > 1)
    exit((int)expected_status);
  return (int)expected_status;
}
