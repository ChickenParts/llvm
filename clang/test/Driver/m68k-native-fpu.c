// RUN: not %clang --target=m68k-next-nextstep -mcpu=M68000 -Xclang -target-feature -Xclang +native-fpu -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=NOFPU
// RUN: not %clang --target=m68k-next-nextstep -mcpu=M68040 -msoft-float -Xclang -target-feature -Xclang +native-fpu -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=SOFTFLOAT

// NOFPU: error: invalid feature combination: +native-fpu requires an 68881 or 68882 FPU
// SOFTFLOAT: error: invalid feature combination: +native-fpu requires an 68881 or 68882 FPU
