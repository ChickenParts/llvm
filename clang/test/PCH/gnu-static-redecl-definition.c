// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -fgnu-static-redecl -x c-header -emit-pch -o %t.pch %S/Inputs/gnu-static-redecl-definition.h
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu89 -fgnu-static-redecl -include-pch %t.pch -emit-llvm -o - %s | FileCheck %s

int pch_target(void) { return 11; }

// The definition in the consuming translation unit must invalidate cached
// linkage from the PCH for both the initializer and the earlier function.
// CHECK: @pch_address_before_definition = {{.*}}global ptr @pch_target
// CHECK-LABEL: define dso_local i32 @pch_target()
// CHECK-LABEL: define dso_local i32 @pch_caller_before_definition()
// CHECK: call i32 @pch_target()
