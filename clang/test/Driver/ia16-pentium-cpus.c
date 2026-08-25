// RUN: %clang -target ia16-none-elf -mcpu=i386 -c %s -o %t.i386.o
// RUN: %clang -target ia16-none-elf -mcpu=i486 -c %s -o %t.i486.o
// RUN: %clang -target ia16-none-elf -mcpu=i586 -c %s -o %t.i586.o
// RUN: %clang -target ia16-none-elf -mcpu=pentium -c %s -o %t.pentium.o
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -c %s -o %t.pmmx.o
// RUN: %clang -target ia16-none-elf -mcpu=pentium_mmx -c %s -o %t.pmmx_alias.o
// RUN: %clang -target ia16-none-elf -mcpu=pentium -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=PENTIUM
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=MMX

// PENTIUM-DAG: #define __i586__ 1
// PENTIUM-DAG: #define __pentium__ 1
// PENTIUM-NOT: #define __MMX__

// MMX-DAG: #define __i586__ 1
// MMX-DAG: #define __pentium__ 1
// MMX-DAG: #define __pentium_mmx__ 1
// MMX-DAG: #define __MMX__ 1

unsigned short identity(unsigned short value) { return value; }
