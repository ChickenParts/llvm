// Verify the two m68k alignment ABIs.  "gnu" (the default) aligns 32-bit
// scalars to 16 bits, as GCC does without -malign-int; "align-int" aligns them
// naturally, which is what the System V m68k supplement specifies.
//
// The frontend's IntAlign/LongAlign/PointerAlign and the backend's data layout
// are driven from the same ABI string, so a mismatch between them is a hard
// error from CodeGen -- these tests check both halves.

// RUN: %clang_cc1 -triple m68k-linux-gnu -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefixes=CHECK,GNU
// RUN: %clang_cc1 -triple m68k-linux-gnu -target-abi gnu -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefixes=CHECK,GNU
// RUN: %clang_cc1 -triple m68k-linux-gnu -target-abi align-int -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefixes=CHECK,ALIGNINT

// GNU:      target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
// ALIGNINT: target datalayout = "E-m:e-p:32:32:32-i8:8:8-i16:16:16-i32:32:32-i64:32:32-i128:32:32-f32:32:32-f64:32:32-a:0:16-n8:16:32-S16"

int alignof_int = _Alignof(int);
// GNU:      @alignof_int = {{.*}} i32 2
// ALIGNINT: @alignof_int = {{.*}} i32 4

int alignof_long = _Alignof(long);
// GNU:      @alignof_long = {{.*}} i32 2
// ALIGNINT: @alignof_long = {{.*}} i32 4

int alignof_ptr = _Alignof(void *);
// GNU:      @alignof_ptr = {{.*}} i32 2
// ALIGNINT: @alignof_ptr = {{.*}} i32 4

// Only 32-bit scalars move; short is 2-byte aligned under both ABIs.
int alignof_short = _Alignof(short);
// CHECK:    @alignof_short = {{.*}} i32 2

// Record layout follows the scalar alignment.
int size_of_record = sizeof(struct { char c; int i; });
// GNU:      @size_of_record = {{.*}} i32 6
// ALIGNINT: @size_of_record = {{.*}} i32 8
// GNU:      !{i32 1, !"target-abi", !"gnu"}
// ALIGNINT: !{i32 1, !"target-abi", !"align-int"}
