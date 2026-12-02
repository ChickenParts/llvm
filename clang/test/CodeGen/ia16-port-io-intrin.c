// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -O2 -S %s -o - | FileCheck %s

unsigned char read_byte(unsigned short port) {
  return __builtin_ia16_inb(port);
}

unsigned short read_word(unsigned short port) {
  return __builtin_ia16_inw(port);
}

void write_byte(unsigned short port, unsigned char value) {
  __builtin_ia16_outb(port, value);
}

void write_word(unsigned short port, unsigned short value) {
  __builtin_ia16_outw(port, value);
}

// CHECK-LABEL: read_byte:
// CHECK: movw 4(%bp), %dx
// CHECK: inb %dx, %al
// CHECK: retw

// CHECK-LABEL: read_word:
// CHECK: movw 4(%bp), %dx
// CHECK: inw %dx, %ax
// CHECK: retw

// CHECK-LABEL: write_byte:
// CHECK: outb %al, %dx
// CHECK: retw

// CHECK-LABEL: write_word:
// CHECK: outw %ax, %dx
// CHECK: retw
