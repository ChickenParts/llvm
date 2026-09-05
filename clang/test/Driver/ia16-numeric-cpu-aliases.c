// RUN: %clang -target ia16-none-elf -march=80386 -c %s -o %t.386.o
// RUN: %clang -target ia16-none-elf -march=80486 -c %s -o %t.486.o
// RUN: %clang -target ia16-none-elf -march=80586 -c %s -o %t.586.o
// RUN: %clang -target ia16-none-elf -march=pentium-mmx -c %s -o %t.pmmx.o
// RUN: %clang -target ia16-none-elf -march=pentium_mmx -c %s -o %t.pmmx-us.o
// RUN: %clang -target ia16-none-elf -march=80586 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=I586
// RUN: %clang -target ia16-none-elf -march=pentium_mmx -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=PMMX

// I586-DAG: #define __i586__ 1
// I586-DAG: #define __pentium__ 1

// PMMX-DAG: #define __i586__ 1
// PMMX-DAG: #define __pentium__ 1
// PMMX-DAG: #define __pentium_mmx__ 1
// PMMX-DAG: #define __MMX__ 1

unsigned short identity(unsigned short value) { return value; }
