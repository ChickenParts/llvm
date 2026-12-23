// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=c23 -Oz -ffreestanding -fno-builtin -ffunction-sections \
// RUN:   -fomit-frame-pointer -mllvm -verify-machineinstrs -S %s -o - \
// RUN:   | FileCheck %s

void put(unsigned char);

void digits(unsigned v) {
  char d[6];
  unsigned char n = 0;
  do {
    d[n++] = (char)('0' + v % 10);
    v /= 10;
  } while (v);
  while (n)
    put((unsigned char)d[--n]);
}

// A BP-relative frame index and a legal SI/DI index form one 8086 address.
// Keep the frame index until PEI can fold its displacement into that address;
// the resulting BP base selects SS without an explicit segment override.
// CHECK-LABEL: digits:
// CHECK-NOT: leaw
// CHECK: movb %{{[a-z]+}}, {{-?[0-9]+}}(%bp,%{{[sd]i}})
// CHECK-NOT: leaw
// CHECK: movb {{-?[0-9]+}}(%bp,%{{[sd]i}}), %{{[a-z]+}}
