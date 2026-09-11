// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -O2 -emit-obj -o %t.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -Os -emit-obj -o %t-os.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -Oz -emit-obj -o %t-oz.o %s

// Newlib strftime reduces signed-byte division to a multiply-high operation.
// Both halves of the byte product must be selectable without a wider CPU.
signed char div25(signed char x) { return x / 25; }
signed char div10(signed char x) { return x / 10; }
unsigned char udiv25(unsigned char x) { return x / 25; }
unsigned char udiv10(unsigned char x) { return x / 10; }
