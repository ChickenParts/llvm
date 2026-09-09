// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -O0 -c %s -o %t.large.o
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -O2 -c %s -o %t.large.opt.o
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -O2 -c %s -o %t.medium.o
// RUN: %clang -target x86_64-none-elf -O2 -c %s -o %t.x86_64.o

// The assembly-text TargetExternalSymbol is not a far code address. It must
// have a legal carrier type even when the program address space is 32-bit
// and the target's general registers are only 16-bit.
void nop(void) { __asm__ volatile("nop"); }
