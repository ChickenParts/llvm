// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <ia16intrin.h>
typedef __ia16_u32 __attribute__((address_space(2))) *ss32_ptr;
__attribute__((target("arch=i386,no-x87"), noinline))
unsigned short below20(ss32_ptr p __attribute__((align_value(4)))) { return *p < 20u; }
__attribute__((target("arch=i386,no-x87"), noinline))
unsigned short beloweq20(ss32_ptr p __attribute__((align_value(4)))) { return *p <= 20u; }
__attribute__((target("arch=i386,no-x87"), noinline))
unsigned short at_least20(ss32_ptr p __attribute__((align_value(4)))) { return *p >= 20u; }
