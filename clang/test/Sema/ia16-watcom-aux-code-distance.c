// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=medium -fwatcom-compat -verify %s

#pragma aux near_then_far parm [ax]
unsigned near_then_far(unsigned) __attribute__((address_space(5))); // expected-note {{previous declaration is here}}
unsigned near_then_far(unsigned) __attribute__((address_space(6))); // expected-error {{conflicting types for 'near_then_far'}}

#pragma aux far_then_near parm [ax]
unsigned far_then_near(unsigned) __attribute__((address_space(6))); // expected-note {{previous declaration is here}}
unsigned far_then_near(unsigned) __attribute__((address_space(5))); // expected-error {{conflicting types for 'far_then_near'}}

#pragma aux same_distance parm [ax]
unsigned same_distance(unsigned) __attribute__((address_space(5)));
unsigned same_distance(unsigned) __attribute__((address_space(5)));
