// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=compiler-rt -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=HARD
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=platform -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=HARD
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float -msoft-float --rtlib=compiler-rt -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float -m68881 --rtlib=compiler-rt -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: rm -rf %t
// RUN: mkdir -p %t/lib/linux/hard-float %t/lib/m68k-unknown-linux-gnu/hard-float
// RUN: touch %t/lib/linux/libclang_rt.builtins-m68k.a %t/lib/linux/hard-float/libclang_rt.builtins-m68k.a
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=compiler-rt -nostartfiles -resource-dir=%t %s 2>&1 | FileCheck %s --check-prefix=LEGACY
// RUN: %clang -### --target=m68k-linux-gnu -msoft-float --rtlib=compiler-rt -nostartfiles -resource-dir=%t %s 2>&1 | FileCheck %s --check-prefix=LEGACY-SOFT
// RUN: touch %t/lib/m68k-unknown-linux-gnu/hard-float/libclang_rt.builtins.a
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=compiler-rt -nostartfiles -resource-dir=%t %s 2>&1 | FileCheck %s --check-prefix=HARD
// HARD: {{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins.a
// SOFT-NOT: {{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins.a
// SOFT: libclang_rt.builtins.a
// LEGACY: {{[/\\]}}linux{{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins-m68k.a
// LEGACY-SOFT-NOT: {{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins
// LEGACY-SOFT: {{[/\\]}}linux{{[/\\]}}libclang_rt.builtins-m68k.a
int main(void) { return 0; }
