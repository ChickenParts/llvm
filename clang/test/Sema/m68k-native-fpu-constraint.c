// RUN: not %clang_cc1 -triple m68k-next-nextstep -target-cpu M68040 -target-feature +isa-68882 -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: %clang_cc1 -triple m68k-next-nextstep -target-cpu M68040 -target-feature +isa-68882 -target-feature +native-fpu -fsyntax-only %s
// RUN: not %clang_cc1 -triple m68k-next-nextstep -target-cpu M68000 -target-feature +native-fpu -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=NOFPU
// RUN: not %clang_cc1 -triple m68k-next-nextstep -target-cpu M68040 -target-feature +isa-68882 -target-feature -isa-68881 -target-feature -isa-68882 -target-feature +native-fpu -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=SOFTFLAG

void native_fpu_constraint(double x) {
  double result;
  __asm__ volatile("fadd.x %1,%0" : "=f"(result) : "f"(x));
}

void native_fpu_clobber(void) { __asm__ volatile("" : : : "fp2"); }

// SOFT: error: invalid output constraint '=f' in asm
// SOFT: error: unknown register name 'fp2' in asm
// NOFPU: error: invalid feature combination: +native-fpu requires an 68881 or 68882 FPU
// SOFTFLAG: error: invalid feature combination: +native-fpu requires an 68881 or 68882 FPU
