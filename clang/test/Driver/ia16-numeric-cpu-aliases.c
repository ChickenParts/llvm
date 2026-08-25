// RUN: %clang -target ia16-none-elf -mcpu=80386 -c %s -o %t.386.o
// RUN: %clang -target ia16-none-elf -mcpu=80486 -c %s -o %t.486.o
// RUN: %clang -target ia16-none-elf -mcpu=80586 -c %s -o %t.586.o
// RUN: %clang -target ia16-none-elf -mcpu=80586 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=I586

// I586-DAG: #define __i586__ 1
// I586-DAG: #define __pentium__ 1

unsigned short identity(unsigned short value) { return value; }
