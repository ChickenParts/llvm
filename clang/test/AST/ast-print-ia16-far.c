// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -std=gnu23 -ast-print %s -o - | FileCheck %s

typedef void far_function(void) __attribute__((ia16_far));

// CHECK: typedef void (far_function)(void) __attribute__((ia16_far));{{$}}

[[clang::ia16_far]] void c23_far(void);
void gnu_far(void) __attribute__((ia16_far));
// CHECK: {{.*}}clang::ia16_far{{.*}}void c23_far(void);{{$}}
// CHECK: void gnu_far(void) __attribute__((ia16_far));{{$}}
