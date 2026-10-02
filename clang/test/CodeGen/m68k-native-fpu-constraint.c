// RUN: %clang -target m68k-next-nextstep -mcpu=M68040 -Xclang -target-feature -Xclang +native-fpu -O0 -S -o - %s | FileCheck %s --check-prefix=O0
// RUN: %clang -target m68k-next-nextstep -mcpu=M68040 -Xclang -target-feature -Xclang +native-fpu -O1 -S -o - %s | FileCheck %s --check-prefix=O1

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

// O0-LABEL: _native_fpu_constraint:
// O0: fmove.d (8,%a6), %fp0
// O0: fadd.x
// O0: fmove.d %fp0, (
// O0: fmove.l %fpsr, %d0
// O0: fmove.d (
// O0: fmove.l %d0, %fpsr
// O0: movem.l (
// O0: rts
// O0-LABEL: _native_fpu_float:
// O0: fmove.s (8,%a6), %fp0
// O0: fadd.x
// O0: fmove.s %fp0, (
// O0: fmove.l %fpsr, %d0
// O0: fmove.s (
// O0: fmove.l %d0, %fpsr
// O0: movem.l (
// O0: rts
// O0-LABEL: _native_fpu_double_return:
// O0: fmove.d (8,%a6), %fp0
// O0: fmove.d %fp0, (
// O0: move.l ({{.*}}), %d0
// O0: move.l ({{.*}}), %d1
// O0: rts
// O0-LABEL: _native_fpu_double_call:
// O0: jsr _native_fpu_double_return
// O0: rts
// O0-LABEL: _native_fpu_float_return:
// O0: fmove.s (8,%a6), %fp0
// O0: move.l (8,%a6), %d0
// O0: rts
// O0-LABEL: _native_fpu_double_call_use:
// O0: jsr _native_fpu_double_return
// O0: fmove.d
// O0: fadd.x
// O0: rts
// O0-LABEL: _native_fpu_clobber_fp2:
// O0: fmove.x %fp2, (
// O0: fmove.x (
// O0-SAME: %fp2
// O0: rts
// O0-LABEL: _native_fpu_readwrite:
// O0: fadd.x
// O0: fmove.d %fp{{[0-7]}}, (
// O0: fmove.l %fpsr, %d0
// O0: fmove.d (
// O0: fmove.l %d0, %fpsr
// O0: movem.l ({{.*}}), %d0
// O0: movem.l %d0, (
// O0: movem.l ({{.*}}), %d0
// O0: movem.l %d0, (
// O0: move.l ({{.*}}), %d0
// O0: move.l ({{.*}}), %d1
// O0: rts

// At O1, unused asm outputs disappear, identity calls forward the original
// D0:D1 or D0 bits, and an output that is returned still crosses its typed
// memory boundary before being marshalled through the NeXT integer ABI.
// O1-LABEL: _native_fpu_constraint:
// O1: fadd.x
// O1: rts
// O1-LABEL: _native_fpu_float:
// O1: fadd.x
// O1: rts
// O1-LABEL: _native_fpu_double_return:
// O1: move.l (4,%sp), %d0
// O1: move.l (8,%sp), %d1
// O1: rts
// O1-LABEL: _native_fpu_double_call:
// O1: move.l (4,%sp), %d0
// O1: move.l (8,%sp), %d1
// O1: rts
// O1-LABEL: _native_fpu_float_return:
// O1: move.l (4,%sp), %d0
// O1: rts
// O1-LABEL: _native_fpu_double_call_use:
// O1: fmove.d (4,%sp), %fp0
// O1: fadd.x
// O1: rts
// O1-LABEL: _native_fpu_clobber_fp2:
// O1: fmove.x %fp2, (
// O1: fmove.x (
// O1-SAME: %fp2
// O1: rts
// O1-LABEL: _native_fpu_readwrite:
// O1: fadd.x
// O1: fmove.d %fp{{[0-7]}}, (
// O1: fmove.l %fpsr, %d0
// O1: fmove.d (
// O1: fmove.l %d0, %fpsr
// O1: movem.l ({{.*}}), %d0
// O1: movem.l %d0, (
// O1: movem.l ({{.*}}), %d0
// O1: movem.l %d0, (
// O1: move.l ({{.*}}), %d0
// O1: move.l ({{.*}}), %d1
// O1: rts
