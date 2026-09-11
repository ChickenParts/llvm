// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small \
// RUN:   -std=gnu23 -O1 -ffreestanding -fno-builtin -emit-obj -o %t.o %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -ffreestanding -fno-builtin -emit-obj -o %t-oz.o %s

// Keep the source reducer independent of headers.  At optimized levels the
// max/min subtraction is folded into an i32 ABD node, whose result must be
// split into IA16 i16 parts during type legalization.
unsigned long unsigned_abs_difference(unsigned long x, unsigned long y) {
  unsigned long max = x > y ? x : y;
  unsigned long min = x > y ? y : x;
  return max - min;
}
