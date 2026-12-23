// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -Oz -ffreestanding -fno-builtin -ffunction-sections \
// RUN:   -fomit-frame-pointer -mllvm -verify-machineinstrs -S %s -o - \
// RUN:   | FileCheck %s --check-prefix=I86
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small \
// RUN:   -Oz -ffreestanding -mllvm -verify-machineinstrs -S %s -o - \
// RUN:   | FileCheck %s --check-prefix=I386

// Byte shifts of a 32-bit value are split into two word operations. On an
// 8086, use the byte subregisters rather than CL and shift/OR instructions.
unsigned long shl8(unsigned long a) { return a << 8; }
// I86-LABEL: shl8:
// I86-NOT: pushw %si
// I86-NOT: shlw
// I86-NOT: shrw
// I86: movb
// I86-NOT: shlw
// I86-NOT: shrw
// I86: retw
// I386-LABEL: shl8:
// I386: shlw $8

unsigned long shr8(unsigned long a) { return a >> 8; }
// I86-LABEL: shr8:
// I86-NOT: pushw %si
// I86-NOT: shlw
// I86-NOT: shrw
// I86: movb
// I86-NOT: shlw
// I86-NOT: shrw
// I86: retw
// I386-LABEL: shr8:
// I386: shrl $24

unsigned long shl16(unsigned long a) { return a << 16; }
// I86-LABEL: shl16:
// I86-NOT: shlw
// I86: retw
unsigned long shr16(unsigned long a) { return a >> 16; }
// I86-LABEL: shr16:
// I86-NOT: shrw
// I86: retw
unsigned long shl24(unsigned long a) { return a << 24; }
// I86-LABEL: shl24:
// I86-NOT: shlw
// I86: retw
unsigned long shr24(unsigned long a) { return a >> 24; }
// I86-LABEL: shr24:
// I86-NOT: shrw
// I86: retw

void put(unsigned char);
void print_bytes(unsigned long a) {
  for (int i = 0; i < 4; ++i) {
    put(a >> 24);
    a <<= 8;
  }
}
// Keep the word-based sequence for live values across calls rather than
// forcing them into the scarce byte-addressable registers and spilling.
// I86-LABEL: print_bytes:
// I86-NOT: Spill
// I86: callw put
// I86-NOT: Reload
// I86: retw
