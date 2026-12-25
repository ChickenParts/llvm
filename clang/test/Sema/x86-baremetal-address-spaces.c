// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=gnu23 -fsyntax-only -verify=bare %s
// RUN: %clang_cc1 -triple i686-unknown-none-elf -std=gnu23 -fsyntax-only -verify=bare %s
// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -std=gnu23 -fsyntax-only -verify=other %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -std=gnu23 -fsyntax-only -verify=other %s
// other-no-diagnostics

#define AS(N) __attribute__((address_space(N)))

typedef unsigned short AS(0) *default_ptr;
typedef unsigned short AS(256) *gs_ptr;
typedef unsigned short AS(257) *fs_ptr;
typedef unsigned short AS(258) *ss_ptr;
typedef unsigned short AS(270) *signed32_ptr;
typedef unsigned short AS(271) *unsigned32_ptr;
typedef unsigned short AS(272) *explicit64_ptr;
static_assert(sizeof(signed32_ptr) == 4);
static_assert(sizeof(unsigned32_ptr) == 4);
static_assert(sizeof(explicit64_ptr) == 8);

unsigned short v;
unsigned read_v(void) {
  return *(const volatile unsigned short __attribute__((address_space(259))) *)(unsigned long)&v; // bare-error {{address space 259 is not supported for data}}
}

// Reject unsupported data spaces even before their first use.
typedef unsigned short AS(1) *as1;     // bare-error {{address space 1 is not supported for data}}
typedef unsigned short AS(5) *as5;     // bare-error {{address space 5 is not supported for data}}
typedef unsigned short AS(6) *as6;     // bare-error {{address space 6 is not supported for data}}
typedef unsigned short AS(7) *as7;     // bare-error {{address space 7 is not supported for data}}
typedef unsigned short AS(255) *as255; // bare-error {{address space 255 is not supported for data}}
typedef unsigned short AS(260) *as260; // bare-error {{address space 260 is not supported for data}}
typedef unsigned short AS(261) *as261; // bare-error {{address space 261 is not supported for data}}
typedef unsigned short AS(273) *as273; // bare-error {{address space 273 is not supported for data}}
