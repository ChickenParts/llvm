// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=tiny -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=medium -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=compact -fwatcom-compat -verify %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=large -fwatcom-compat -verify %s

#pragma aux near_then_far parm [ax]
unsigned near_then_far(unsigned) __attribute__((address_space(5))); // expected-note {{previous declaration is here}}
unsigned near_then_far(unsigned) __attribute__((address_space(6))); // expected-error {{conflicting types for 'near_then_far'}}

#pragma aux far_then_near parm [ax]
unsigned far_then_near(unsigned) __attribute__((address_space(6))); // expected-note {{previous declaration is here}}
unsigned far_then_near(unsigned) __attribute__((address_space(5))); // expected-error {{conflicting types for 'far_then_near'}}

#pragma aux same_distance parm [ax]
unsigned same_distance(unsigned) __attribute__((address_space(5)));
unsigned same_distance(unsigned) __attribute__((address_space(5)));

// A later aux pragma must reject a near/far conflict already present in the
// redeclaration chain. Ordinary functions keep the existing compatibility
// behavior when no aux contract is applied.
unsigned late_near_then_far(unsigned) __attribute__((address_space(5))); // expected-note {{previous declaration is here}}
unsigned late_near_then_far(unsigned) __attribute__((address_space(6)));
#pragma aux late_near_then_far parm [ax] // expected-error {{conflicting types for 'late_near_then_far'}}

unsigned late_far_then_near(unsigned) __attribute__((address_space(6))); // expected-note {{previous declaration is here}}
unsigned late_far_then_near(unsigned) __attribute__((address_space(5)));
#pragma aux late_far_then_near parm [ax] // expected-error {{conflicting types for 'late_far_then_near'}}

unsigned late_same_distance(unsigned) __attribute__((address_space(5)));
unsigned late_same_distance(unsigned) __attribute__((address_space(5)));
#pragma aux late_same_distance parm [ax] // expected-note {{'#pragma aux' applied __watcall calling convention to 'late_same_distance'}}

unsigned ordinary_near_then_far(unsigned) __attribute__((address_space(5)));
unsigned ordinary_near_then_far(unsigned) __attribute__((address_space(6)));
