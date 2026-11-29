// RUN: %clang_cc1 -triple m68k-linux-gnu -fexperimental-strict-floating-point -frounding-math -ffp-exception-behavior=strict -ffp-contract=on -O2 -emit-llvm %s -o - | FileCheck %s

#pragma STDC FENV_ACCESS ON
#pragma STDC FP_CONTRACT ON

float muladd_f32(float a, float b, float c) { return a * b + c; }
double muladd_f64(double a, double b, double c) { return a * b + c; }

// CHECK-LABEL: define{{.*}} @muladd_f32(
// CHECK: call float @llvm.experimental.constrained.fmuladd.f32(float %a, float %b, float %c, metadata !"round.dynamic", metadata !"fpexcept.strict")
// CHECK-LABEL: define{{.*}} @muladd_f64(
// CHECK: call double @llvm.experimental.constrained.fmuladd.f64(double %a, double %b, double %c, metadata !"round.dynamic", metadata !"fpexcept.strict")
