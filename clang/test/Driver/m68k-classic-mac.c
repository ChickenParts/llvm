// RUN: %clang -target m68k-apple-classic-elf -mcpu=M68000 -### -c %s 2>&1 | FileCheck %s

// CHECK: "-cc1"
// CHECK-SAME: "-triple" "m68k-apple-classic-elf"
// CHECK-SAME: "-target-cpu" "M68000"
