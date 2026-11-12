// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=medium -fwatcom-compat -emit-pch -x c-header %s -o %t.pch
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=medium -fwatcom-compat -include-pch %t.pch -verify -verify-ignore-unexpected=note %s

#ifndef IA16_AUX_CODE_DISTANCE_PCH
#define IA16_AUX_CODE_DISTANCE_PCH
unsigned pch_near_then_far(unsigned) __attribute__((address_space(5)));
unsigned pch_near_then_far(unsigned) __attribute__((address_space(6)));
#else
#pragma aux pch_near_then_far parm [ax] // expected-error {{conflicting types for 'pch_near_then_far'}}
#endif
