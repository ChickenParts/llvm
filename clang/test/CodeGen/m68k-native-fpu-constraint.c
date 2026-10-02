// RUN: %clang -target m68k-next-nextstep -mcpu=M68040 -Xclang -target-feature -Xclang +native-fpu -O0 -S -o - %s | FileCheck %s

void native_fpu_constraint(double x) {
  double result;
  __asm__ volatile("fadd.x %1,%0" : "=f"(result) : "f"(x));
}

void native_fpu_float(float x) {
  float result;
  __asm__ volatile("fadd.x %1,%0" : "=f"(result) : "f"(x));
}

double native_fpu_double_return(double x) { return x; }

double native_fpu_double_call(double x) {
  return native_fpu_double_return(x);
}

float native_fpu_float_return(float x) { return x; }

void native_fpu_double_call_use(double x) {
  double result = native_fpu_double_return(x);
  __asm__ volatile("fadd.x %0,%0" : : "f"(result));
}

void native_fpu_clobber_fp2(void) { __asm__ volatile("" : : : "fp2"); }

double native_fpu_readwrite(double left, double right) {
  double result = left;
  __asm__ volatile("fadd.x %1,%0" : "+f"(result) : "f"(right));
  return result;
}

// CHECK-LABEL: _native_fpu_constraint:
// CHECK: fmove.d (8,%a6), %fp0
// CHECK: fmove.d %fp0, (8,%sp)
// CHECK: fmove.d (8,%sp), %fp0
// CHECK: fadd.x
// CHECK: fmove.d %fp0, (0,%sp)
// CHECK: rts
// CHECK-LABEL: _native_fpu_float:
// CHECK: fmove.s (8,%a6), %fp0
// CHECK: fmove.s (8,%a6), %fp0
// CHECK: fadd.x
// CHECK: fmove.s %fp0,
// CHECK: rts
// CHECK-LABEL: _native_fpu_double_return:
// CHECK: fmove.d (8,%a6), %fp0
// CHECK-NOT: %a0
// CHECK: move.l
// CHECK: %d0
// CHECK: %d1
// CHECK: rts
// CHECK-LABEL: _native_fpu_double_call:
// CHECK: jsr _native_fpu_double_return
// CHECK: rts
// CHECK-LABEL: _native_fpu_float_return:
// CHECK: fmove.s (8,%a6), %fp0
// CHECK: move.l (8,%a6), %d0
// CHECK: rts
// CHECK-LABEL: _native_fpu_double_call_use:
// CHECK: jsr _native_fpu_double_return
// CHECK: fmove.d
// CHECK: rts
// CHECK-LABEL: _native_fpu_clobber_fp2:
// CHECK: fmove.x %fp2, ({{.*}})
// CHECK: fmove.x ({{.*}}), %fp2
// CHECK: rts
// CHECK-LABEL: _native_fpu_readwrite:
// CHECK: fmove.d
// CHECK: fadd.x
// CHECK: move.l
// CHECK: %d0
// CHECK: %d1
// CHECK: rts
