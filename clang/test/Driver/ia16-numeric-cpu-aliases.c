// RUN: %clang -target ia16-none-elf -mcpu=80386 -c %s -o %t.386-numeric.o
// RUN: %clang -target ia16-none-elf -mcpu=i386 -c %s -o %t.386-canonical.o
// RUN: %clang -target ia16-none-elf -mcpu=80486 -c %s -o %t.486-numeric.o
// RUN: %clang -target ia16-none-elf -mcpu=i486 -c %s -o %t.486-canonical.o
// RUN: %clang -target ia16-none-elf -mcpu=80586 -c %s -o %t.586-numeric.o
// RUN: %clang -target ia16-none-elf -mcpu=i586 -c %s -o %t.586-canonical.o
// RUN: %clang -target ia16-none-elf -mcpu=pentium -c %s -o %t.pentium.o
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -c %s -o %t.mmx-hyphen.o
// RUN: %clang -target ia16-none-elf -mcpu=pentium_mmx -c %s -o %t.mmx-underscore.o
// RUN: %clang -target ia16-none-elf -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=I8086 --implicit-check-not=__i386
// RUN: %clang -target ia16-none-elf -mcpu=80586 -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=I586
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=MMX
// RUN: %clang -target ia16-none-elf -mcpu=pentium_mmx -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=MMX
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -mno-mmx -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=NO-MMX --implicit-check-not=__MMX__
// RUN: %clang -target ia16-none-elf -mcpu=pentium-mmx -### -c %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=DRIVER

// I8086-DAG: #define __8086__ 1
// I8086-DAG: #define __IA16__ 1
// I8086-DAG: #define __ia16__ 1

// I586-DAG: #define __i586__ 1
// I586-DAG: #define __pentium__ 1

// MMX-DAG: #define __MMX__ 1
// MMX-DAG: #define __i586__ 1
// MMX-DAG: #define __pentium__ 1
// MMX-DAG: #define __pentium_mmx__ 1
// MMX-DAG: #define __tune_pentium_mmx__ 1

// NO-MMX-DAG: #define __pentium_mmx__ 1
// DRIVER: "-target-cpu" "pentium-mmx"

unsigned short identity(unsigned short value) { return value; }
