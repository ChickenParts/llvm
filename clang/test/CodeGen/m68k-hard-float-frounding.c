// REQUIRES: m68k-registered-target
// RUN: %clang -target m68k-linux-gnu -mcpu=68040 -mhard-float -Xclang -fexperimental-strict-floating-point -frounding-math -O2 -Xclang -disable-llvm-passes -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target m68k-linux-gnu -mcpu=68040 -mhard-float -Xclang -fexperimental-strict-floating-point -frounding-math -O0 -S %s -o - | FileCheck %s --check-prefix=ASM-O0
// RUN: %clang -target m68k-linux-gnu -mcpu=68040 -mhard-float -Xclang -fexperimental-strict-floating-point -frounding-math -O2 -S %s -o - | FileCheck %s --check-prefix=ASM-O2

double add(double a, double b) { return a + b; }

// IR-LABEL: define{{.*}} double @add(
// IR: call double @llvm.experimental.constrained.fadd.f64(double {{.*}}, double {{.*}}, metadata !"round.dynamic", metadata !"fpexcept.ignore")
// ASM-O0-LABEL: add:
// ASM-O0: move.l #5, (
// ASM-O0: jsr {{.*}}__m68k_strict_adddf_bits
// ASM-O2-LABEL: add:
// ASM-O2: move.l #5, (
// ASM-O2: jsr {{.*}}__m68k_strict_adddf_bits
