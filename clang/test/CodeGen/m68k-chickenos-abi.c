// ChickenOS's m68k ABI aligns 32-bit scalars naturally (like NetBSD, unlike
// Linux/m68k), with the generic aggregate and stack alignment.  An explicit
// -mno-align-int still selects the GNU layout.
// RUN: %clang_cc1 -triple m68k-unknown-chickenos-mlibc -emit-llvm -o - %s | FileCheck %s --check-prefix=CHICKENOS
// RUN: %clang_cc1 -triple m68k-unknown-chickenos-mlibc -target-abi gnu -emit-llvm -o - %s | FileCheck %s --check-prefix=GNU
// RUN: %clang_cc1 -triple m68k-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s --check-prefix=GNU

// CHICKENOS: target datalayout = "E-m:e-p:32:32:32-i8:8:8-i16:16:16-i32:32:32-i64:32:32-i128:32:32-f32:32:32-f64:32:32-a:0:16-n8:16:32-S16"
// GNU: target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"

struct s { char c; int i; };
_Static_assert(_Alignof(int) == 4 || _Alignof(int) == 2, "");
int align_of_int = _Alignof(int);
int offset_of_i = __builtin_offsetof(struct s, i);
// CHICKENOS: @align_of_int = global i32 4
// CHICKENOS: @offset_of_i = global i32 4
// GNU: @align_of_int = global i32 2
// GNU: @offset_of_i = global i32 2
