// RUN: %clang --target=ia16-pc-msdos -march=80186 -ffreestanding -O2 -c %s -o %t.186.o
// RUN: %clang --target=ia16-pc-msdos -march=80286 -ffreestanding -O2 -c %s -o %t.286.o
// RUN: %clang --target=ia16-pc-msdos -march=i386 -ffreestanding -O2 -c %s -o %t.386.o
// RUN: %clang --target=ia16-pc-msdos -march=pentium-mmx -ffreestanding -O2 -c %s -o %t.mmx.o
// RUN: llvm-objdump -d --mattr=+16bit-mode %t.386.o | FileCheck %s
// RUN: not %clang --target=ia16-pc-msdos -march=8086 -ffreestanding -O2 -c %s -o %t.8086.o 2>&1 | FileCheck %s --check-prefix=REJECT
// RUN: not %clang --target=ia16-pc-msdos -march=v20 -ffreestanding -O2 -c %s -o %t.v20.o 2>&1 | FileCheck %s --check-prefix=REJECT

extern void unreachable(void);

// CHECK-LABEL: <trap>:
// CHECK: 0f 0b{{[[:space:]]+}}ud2
// CHECK-NOT: call
// REJECT: error: instruction requires: an Intel 80186 or later
void trap(void) {
  __builtin_trap();
  unreachable();
}
