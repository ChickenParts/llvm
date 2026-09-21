// REQUIRES: m68k-registered-target
// NetBSD defaults to SVR4 scalar alignment. Explicit gnu/-mno-align-int
// overrides scalar alignment, but never changes the NetBSD stack convention.
// RUN: %clang_cc1 -triple m68k-unknown-netbsd -emit-llvm -o %t.default.ll %s
// RUN: FileCheck %s --check-prefixes=CHECK,NATURAL < %t.default.ll
// RUN: %clang_cc1 -triple m68k-unknown-netbsd -target-abi gnu -emit-llvm -o %t.gnu.ll %s
// RUN: FileCheck %s --check-prefixes=CHECK,GNU < %t.gnu.ll
// RUN: %clang_cc1 -triple m68k-unknown-netbsd -target-abi align-int -emit-llvm -o %t.natural.ll %s
// RUN: FileCheck %s --check-prefixes=CHECK,NATURAL < %t.natural.ll
// Exercise the backend's new shared target-machine data-layout constructor.
// RUN: llc -mtriple=m68k-unknown-netbsd -verify-machineinstrs -filetype=obj %t.default.ll -o %t.default.o
// RUN: llc -mtriple=m68k-unknown-netbsd -target-abi=gnu -verify-machineinstrs -filetype=obj %t.gnu.ll -o %t.gnu.o
// RUN: llc -mtriple=m68k-unknown-netbsd -target-abi=align-int -verify-machineinstrs -filetype=obj %t.natural.ll -o %t.natural.o

// GNU: target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:32-n8:16:32-S32"
// NATURAL: target datalayout = "E-m:e-p:32:32:32-i8:8:8-i16:16:16-i32:32:32-i64:32:32-i128:32:32-f32:32:32-f64:32:32-a:0:32-n8:16:32-S32"
int alignof_int = _Alignof(int);
// GNU: @alignof_int = {{.*}} i32 2
// NATURAL: @alignof_int = {{.*}} i32 4
int alignof_long = _Alignof(long);
// GNU: @alignof_long = {{.*}} i32 2
// NATURAL: @alignof_long = {{.*}} i32 4
int alignof_ptr = _Alignof(void *);
// GNU: @alignof_ptr = {{.*}} i32 2
// NATURAL: @alignof_ptr = {{.*}} i32 4
int alignof_double = _Alignof(double);
// GNU: @alignof_double = {{.*}} i32 2
// NATURAL: @alignof_double = {{.*}} i32 4
int alignof_short = _Alignof(short);
// CHECK: @alignof_short = {{.*}} i32 2
int size_of_record = sizeof(struct { char c; int i; });
// GNU: @size_of_record = {{.*}} i32 6
// NATURAL: @size_of_record = {{.*}} i32 8

int load_value(const int *p) { return *p; }
