// RUN: %clang --target=m68k-linux-gnu -mcpu=68040 -mhard-float -O2 -fno-math-errno -S -emit-llvm %s -o - | FileCheck %s
//
// These ordinary C math builtins reach the backend as LLVM intrinsics when
// errno is not required. The M68k backend must lower them to hard-ABI libm
// calls on 68040/68060 rather than unsupported FPU transcendental opcodes.

float sin_f32(float x) { return __builtin_sinf(x); }
double sin_f64(double x) { return __builtin_sin(x); }
float cos_f32(float x) { return __builtin_cosf(x); }
double cos_f64(double x) { return __builtin_cos(x); }
float tan_f32(float x) { return __builtin_tanf(x); }
double tan_f64(double x) { return __builtin_tan(x); }
float exp_f32(float x) { return __builtin_expf(x); }
double exp_f64(double x) { return __builtin_exp(x); }
float exp2_f32(float x) { return __builtin_exp2f(x); }
double exp2_f64(double x) { return __builtin_exp2(x); }
float log_f32(float x) { return __builtin_logf(x); }
double log_f64(double x) { return __builtin_log(x); }
float log2_f32(float x) { return __builtin_log2f(x); }
double log2_f64(double x) { return __builtin_log2(x); }
float log10_f32(float x) { return __builtin_log10f(x); }
double log10_f64(double x) { return __builtin_log10(x); }
float pow_f32(float x, float y) { return __builtin_powf(x, y); }
double pow_f64(double x, double y) { return __builtin_pow(x, y); }

// CHECK-LABEL: define{{.*}} @sin_f32(
// CHECK: call float @llvm.sin.f32(
// CHECK-LABEL: define{{.*}} @sin_f64(
// CHECK: call double @llvm.sin.f64(
// CHECK-LABEL: define{{.*}} @cos_f32(
// CHECK: call float @llvm.cos.f32(
// CHECK-LABEL: define{{.*}} @cos_f64(
// CHECK: call double @llvm.cos.f64(
// CHECK-LABEL: define{{.*}} @tan_f32(
// CHECK: call float @llvm.tan.f32(
// CHECK-LABEL: define{{.*}} @tan_f64(
// CHECK: call double @llvm.tan.f64(
// CHECK-LABEL: define{{.*}} @exp_f32(
// CHECK: call float @llvm.exp.f32(
// CHECK-LABEL: define{{.*}} @exp_f64(
// CHECK: call double @llvm.exp.f64(
// CHECK-LABEL: define{{.*}} @exp2_f32(
// CHECK: call float @llvm.exp2.f32(
// CHECK-LABEL: define{{.*}} @exp2_f64(
// CHECK: call double @llvm.exp2.f64(
// CHECK-LABEL: define{{.*}} @log_f32(
// CHECK: call float @llvm.log.f32(
// CHECK-LABEL: define{{.*}} @log_f64(
// CHECK: call double @llvm.log.f64(
// CHECK-LABEL: define{{.*}} @log2_f32(
// CHECK: call float @llvm.log2.f32(
// CHECK-LABEL: define{{.*}} @log2_f64(
// CHECK: call double @llvm.log2.f64(
// CHECK-LABEL: define{{.*}} @log10_f32(
// CHECK: call float @llvm.log10.f32(
// CHECK-LABEL: define{{.*}} @log10_f64(
// CHECK: call double @llvm.log10.f64(
// CHECK-LABEL: define{{.*}} @pow_f32(
// CHECK: call float @llvm.pow.f32(
// CHECK-LABEL: define{{.*}} @pow_f64(
// CHECK: call double @llvm.pow.f64(
