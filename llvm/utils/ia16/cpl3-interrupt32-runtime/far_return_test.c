// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "layout.h"

volatile unsigned far_return_operation
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_eax __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_ebx __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_ecx __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_edx __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_esi __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_edi __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_ebp __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_eflags __attribute__((section(".client.data"))) =
    0;
volatile unsigned far_return_esp_before
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_esp_after
    __attribute__((section(".client.data"))) = 0;
volatile unsigned far_return_marker
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_return_cs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_return_ds
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_return_es
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_return_fs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_return_gs
    __attribute__((section(".client.data"))) = 0;
volatile unsigned short far_return_ss
    __attribute__((section(".client.data"))) = 0;

void far_return_probe(unsigned operation);

[[gnu::section(".client.text")]] unsigned far_return_test(void) {
  for (unsigned operation = 0; operation != 2; ++operation) {
    far_return_marker = 0;
    far_return_probe(operation);

    unsigned expected_eax = 0xa0a0b000u | operation;
    if (far_return_operation != operation || far_return_eax != expected_eax ||
        far_return_ebx != 0xb1b2b3b4u ||
        far_return_ecx != 0xc1c2c3c4u ||
        far_return_edx != 0xd1d2d3d4u ||
        far_return_esi != 0xe1e2e3e4u ||
        far_return_edi != 0xf1f2f3f4u ||
        far_return_ebp != 0x13579bdfu ||
        far_return_eflags != 0x00000457u ||
        far_return_esp_before != far_return_esp_after ||
        far_return_cs != ClientCode || far_return_ds != ClientData ||
        far_return_es != ClientData || far_return_fs != ClientData ||
        far_return_gs != ClientStack || far_return_ss != ClientStack ||
        far_return_marker != 0x39500000u)
      return 0;
  }
  return 1;
}
