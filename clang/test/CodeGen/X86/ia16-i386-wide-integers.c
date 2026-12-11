// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -Oz -ffreestanding -mllvm -verify-machineinstrs -S -o - %s | FileCheck %s --check-prefixes=DWORD,I386
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -Oz -ffreestanding -mllvm -verify-machineinstrs -S -o - %s | FileCheck %s --check-prefixes=DWORD,I8086
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=small -Oz -ffreestanding -mllvm -verify-machineinstrs -c -o %t %s
// RUN: llvm-objdump -d --mattr=+16bit-mode %t | FileCheck %s --check-prefix=BYTES

#include <ia16intrin.h>

typedef unsigned long u32;
typedef unsigned long long u64;

__attribute__((target("arch=i386")))
void dword_store(u32 *p, u32 n) {
  p[0] = n;
  p[1] = p[2] + n;
}

// DWORD-LABEL: dword_store:
// DWORD: movl {{[0-9]+}}(%bp), [[REG:%e[a-z]+]]
// DWORD: movl [[REG]], ([[BASE:%[a-z]+]])
// DWORD: addl 8([[BASE]]), [[REG]]
// DWORD: movl [[REG]], 4([[BASE]])
// DWORD: retw
// BYTES-LABEL: <dword_store>:
// BYTES: {{:[ \t]+}}66 8b {{.*}} movl 0x6(%bp), %eax
// BYTES: {{:[ \t]+}}66 89 {{.*}} movl %eax, (%bx)
// BYTES: {{:[ \t]+}}66 03 {{.*}} addl 0x8(%bx), %eax
// BYTES: {{:[ \t]+}}66 89 {{.*}} movl %eax, 0x4(%bx)

u32 add32(u32 a, u32 b) { return a + b; }

// I386-LABEL: add32:
// I386: addl
// I386: retw
// I8086-LABEL: add32:
// I8086-NOT: addl
// I8086: addw
// I8086: adcw
// I8086: retw

unsigned less64(u64 a, u64 b) { return a < b; }
// I386-LABEL: less64:
// I386: cmpl
// I386: sbbl
// I386: retw

u64 sub64(u64 a, u64 b) { return a - b; }
// I386-LABEL: sub64:
// I386: subl
// I386: sbbl
// I386: retw

u64 mask64(u64 a, u64 b, u64 c) { return (a & b) ^ c; }
// I386-LABEL: mask64:
// I386-COUNT-2: andl
// I386-COUNT-2: xorl
// I386: retw

u64 shift_right64(u64 a, unsigned n) { return a >> n; }
// I386-LABEL: shift_right64:
// I386-NOT: call
// I386: shrdl
// I386-NOT: call
// I386: retw

volatile u32 interrupt_state;

__attribute__((target("arch=i386"), interrupt))
void word_frame_interrupt(ia16_interrupt_frame_ptr_t frame) {
  interrupt_state = (interrupt_state ^ 0xdeadbeefUL) + 9;
}
// DWORD-LABEL: word_frame_interrupt:
// DWORD-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// DWORD: iretw

u64 shift_left64(u64 a, unsigned n) { return a << n; }
// I386-LABEL: shift_left64:
// I386-NOT: call
// I386: shldl
// I386-NOT: call
// I386: retw

long long shift_signed64(long long a, unsigned n) { return a >> n; }
// I386-LABEL: shift_signed64:
// I386-NOT: call
// I386: shrdl
// I386-NOT: call
// I386: retw

u64 add64(u64 a, u64 b) { return a + b; }

// I386-LABEL: add64:
// I386: addl
// I386: adcl
// I386: retw
// I8086-LABEL: add64:
// I8086-NOT: addl
// I8086: addw
// I8086: adcw
// I8086: retw
