// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <ia16intrin.h>

extern volatile unsigned short int15_data_signature;
extern const unsigned short e820_service_segment;

[[clang::ia16_far, gnu::noinline, gnu::section(".service"),
  gnu::target("arch=i386,no-x87")]]
unsigned short e820_service_marker(void) {
  return __builtin_ia16_read_cs() == e820_service_segment
             ? int15_data_signature : 0;
}
