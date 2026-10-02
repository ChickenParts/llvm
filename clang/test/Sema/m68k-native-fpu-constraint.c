// RUN: not %clang -target m68k-next-nextstep -mcpu=M68040 -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: %clang -target m68k-next-nextstep -mcpu=M68040 -Xclang -target-feature -Xclang +native-fpu -fsyntax-only %s
// RUN: not %clang -target m68k-next-nextstep -mcpu=M68000 -Xclang -target-feature -Xclang +native-fpu -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=NOFPU
// RUN: not %clang -target m68k-next-nextstep -mcpu=M68040 -msoft-float -Xclang -target-feature -Xclang +native-fpu -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=SOFTFLAG

void native_fpu_constraint(double x) {
  double result;
  __asm__ volatile("fadd.x %1,%0" : "=f"(result) : "f"(x));
}

void native_fpu_clobber(void) { __asm__ volatile("" : : : "fp2"); }

// SOFT: error: invalid output constraint '=f' in asm
// SOFT: error: unknown register name 'fp2' in asm
// NOFPU: error: invalid feature combination: +native-fpu requires an 68881 or 68882 FPU
// SOFTFLAG: error: invalid feature combination: +native-fpu requires an 68881 or 68882 FPU
