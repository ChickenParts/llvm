// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=compiler-rt -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=HARD
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=platform -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=HARD
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float -msoft-float --rtlib=compiler-rt -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float -m68881 --rtlib=compiler-rt -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: rm -rf %t
// RUN: mkdir -p %t/lib/linux/hard-float %t/lib/linux/m68000 %t/lib/m68k-unknown-linux-gnu/hard-float
// RUN: touch %t/lib/linux/libclang_rt.builtins-m68k.a %t/lib/linux/m68000/libclang_rt.builtins-m68k.a %t/lib/linux/hard-float/libclang_rt.builtins-m68k.a
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=compiler-rt -nostartfiles -resource-dir=%t %s 2>&1 | FileCheck %s --check-prefix=LEGACY
// RUN: %clang -### --target=m68k-linux-gnu -msoft-float --rtlib=compiler-rt -nostartfiles -resource-dir=%t %s 2>&1 | FileCheck %s --check-prefix=LEGACY-SOFT
// RUN: rm %t/lib/linux/m68000/libclang_rt.builtins-m68k.a
// RUN: touch %t/lib/m68k-unknown-linux-gnu/hard-float/libclang_rt.builtins.a
// RUN: touch %t/input.o
// RUN: not %clang -### --target=m68k-linux-gnu -mcpu=68000 -mhard-float --rtlib=libgcc %t/input.o 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang -### --target=m68k-linux-gnu -mcpu=68000 -mhard-float -nostdlib %t/input.o 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang -### --target=m68k-linux-gnu -mcpu=68000 -mhard-float -nodefaultlibs %t/input.o 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang -### --target=m68k-linux-gnu -mcpu=68000 -mhard-float -r %t/input.o 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang -### --target=m68k-linux-gnu -mcpu=68000 -mhard-float --rtlib=compiler-rt -resource-dir=%t %t/input.o 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang -### --target=m68k-linux-gnu -mcpu=68020 -msoft-float -mhard-float --rtlib=compiler-rt -resource-dir=%t %t/input.o 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=compiler-rt -resource-dir=%t %t/input.o 2>&1 | FileCheck %s --check-prefix=HARD
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68000 -mhard-float -msoft-float --rtlib=compiler-rt -resource-dir=%t %t/input.o 2>&1 | FileCheck %s --check-prefix=QUERY-000
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68000 -mhard-float -m68881 --rtlib=compiler-rt -resource-dir=%t %t/input.o 2>&1 | FileCheck %s --check-prefix=QUERY-000
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68000 -msoft-float --rtlib=libgcc -resource-dir=%t %t/input.o 2>&1 | FileCheck %s --check-prefix=LINK-LIBGCC
// RUN: %clang -### --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=compiler-rt -nostartfiles -resource-dir=%t %s 2>&1 | FileCheck %s --check-prefix=HARD
// RUN: touch %t/lib/m68k-unknown-linux-gnu/libclang_rt.builtins.a
// RUN: %clang --target=m68k-linux-gnu -mcpu=68000 -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-000
// RUN: %clang --target=m68k-linux-gnu -mcpu=common -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-000
// RUN: %clang --target=m68k-linux-gnu -mcpu=68010 -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-010
// RUN: %clang --target=m68k-linux-gnu -mcpu=68020 -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-020
// RUN: %clang --target=m68k-linux-gnu -mcpu=68040 -mhard-float -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-020
// RUN: %clang --target=m68k-linux-gnu -mcpu=68060 -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-020
// RUN: %clang --target=m68k-linux-gnu -mhard-float -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-000
// RUN: %clang --target=m68k-linux-gnu -mhard-float -m68881 --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=QUERY-000
// RUN: not %clang --target=m68k-linux-gnu -mcpu=68020 -mhard-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang --target=m68k-linux-gnu -mcpu=68020 -mhard-float --rtlib=libgcc -resource-dir=%t -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang --target=m68k-linux-gnu -mcpu=68000 -msoft-float -mhard-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=FLOOR
// RUN: not %clang --target=m68k-linux-gnu -mcpu=invalid -msoft-float --rtlib=compiler-rt -resource-dir=%t -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=BAD-CPU
// RUN: %clang --target=m68k-linux-gnu -mcpu=68040 -mhard-float --rtlib=libgcc -resource-dir=%t -print-libgcc-file-name | FileCheck %s --check-prefix=LIBGCC
// HARD: {{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins.a
// SOFT-NOT: {{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins.a
// SOFT: libclang_rt.builtins.a
// LEGACY: {{[/\\]}}linux{{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins-m68k.a
// LEGACY-SOFT-NOT: {{[/\\]}}hard-float{{[/\\]}}libclang_rt.builtins
// LEGACY-SOFT: {{[/\\]}}linux{{[/\\]}}m68000{{[/\\]}}libclang_rt.builtins-m68k.a
// QUERY-000: {{[/\\]}}m68k-unknown-linux-gnu{{[/\\]}}m68000{{[/\\]}}libclang_rt.builtins.a
// QUERY-000-NOT: {{[/\\]}}m68010{{[/\\]}}
// QUERY-010: {{[/\\]}}m68k-unknown-linux-gnu{{[/\\]}}m68010{{[/\\]}}libclang_rt.builtins.a
// QUERY-020: {{[/\\]}}m68k-unknown-linux-gnu{{[/\\]}}m68020{{[/\\]}}libclang_rt.builtins.a
// FLOOR: error: unsupported option '-mhard-float'{{.*}}requires -mcpu=68040 or 68060
// FLOOR-NOT: libclang_rt.builtins
// BAD-CPU: error: unsupported option '-mcpu=invalid'
// BAD-CPU-NOT: libclang_rt.builtins
// LIBGCC: libgcc.a
// LINK-LIBGCC: "-lgcc"
int main(void) { return 0; }
