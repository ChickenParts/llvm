// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -Oz -fno-optimize-sibling-calls -S %s -o - | FileCheck %s --check-prefix=I86
// RUN: %clang -target ia16-none-elf -march=8086 -Oz -fno-optimize-sibling-calls -c %s -o %t.o
// RUN: %clang -target ia16-none-omf -march=8086 -Oz -fno-optimize-sibling-calls -c %s -o %t.omf
// RUN: %clang -target ia16-none-elf -march=80186 -Oz -fno-optimize-sibling-calls -S %s -o - | FileCheck %s --check-prefix=I186
// RUN: %clang -target ia16-none-elf -march=80186 -Oz -fno-optimize-sibling-calls -c %s -o %t.186.o
// RUN: %clang -target i386-none-elf -Oz -c %s -o %t.i386.o

extern void sink(unsigned short, unsigned short, unsigned short);
void constants(void) { sink(0, 0, 0); }
void words(unsigned short a, unsigned short b, unsigned short c) {
  sink(a, b, c);
}
void mixed(unsigned short a) { sink(a, 0x1234, 0xffff); }

// Each argument consumes exactly two bytes, and the 8086 cannot PUSH an
// immediate. Materialize constants in a word register before pushing.
// I86-LABEL: constants:
// I86-NOT: pushl
// I86-NOT: pushw $
// I86: xorw %[[ZERO:[a-z]+]], %[[ZERO]]
// I86-NEXT: pushw %[[ZERO]]
// I86-NEXT: pushw %[[ZERO]]
// I86-NEXT: pushw %[[ZERO]]
// I86-NEXT: callw sink
// I86-NEXT: addw $6, %sp
// I86-LABEL: words:
// I86-NOT: pushl
// I86: callw sink
// I86-NEXT: addw $6, %sp
// I86-LABEL: mixed:
// I86-NOT: pushl
// I86-NOT: pushw $
// I86: callw sink
// I86-NEXT: addw $6, %sp

// I186-LABEL: constants:
// I186: pushw $0
// I186-NEXT: pushw $0
// I186-NEXT: pushw $0
// I186-NEXT: callw sink
// I186-NEXT: addw $6, %sp

extern unsigned short sink_one(unsigned short);
extern unsigned short sink_two(unsigned short, unsigned short);
unsigned short one_arg(unsigned short a) { return sink_one(a); }
unsigned short two_args(unsigned short a, unsigned short b) {
  return sink_two(a, b);
}
// Stack cleanup must discard word-sized slots, and must not overwrite AX,
// which holds the return value from the call.
// I86-LABEL: one_arg:
// I86: callw sink_one
// I86-NEXT: popw %cx
// I86-LABEL: two_args:
// I86: callw sink_two
// I86-NEXT: popw %cx
// I86-NEXT: popw %dx
