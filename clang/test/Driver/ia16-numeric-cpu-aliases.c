// RUN: %clang -target ia16-none-elf -mcpu=80386 -c %s -o %t.386.o
// RUN: %clang -target ia16-none-elf -mcpu=80486 -c %s -o %t.486.o

unsigned short identity(unsigned short value) { return value; }
