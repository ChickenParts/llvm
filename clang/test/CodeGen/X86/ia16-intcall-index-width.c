// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=i386 -ffreestanding -O2 -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s --check-prefixes=WIDE,FRAME32
// RUN: %clang --target=ia16-pc-msdos -march=i386 -ffreestanding -Oz -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s --check-prefixes=WIDE,FRAME32
// RUN: %clang --target=ia16-pc-msdos -march=8086 -ffreestanding -O2 -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s --check-prefixes=BASE,FRAME32

#include <ia16intrin.h>

void call_word(ia16_regs_t *regs) { __ia16_intcall(0x31, regs); }
void call_push(ia16_regs_t *regs) { __ia16_intcall_push(0x31, 0x1234, regs); }

__attribute__((target("arch=i386,no-x87")))
void call_dword(ia16_regs32_t *regs) { __ia16_intcall32(0x31, regs); }

// WIDE-LABEL: call_word:
// WIDE: pushl %edi
// WIDE-NEXT: pushl %ebp
// WIDE: pushl %esi
// WIDE: movzwl %ss:10(%si), %edi
// WIDE-NEXT: movzwl %ss:12(%si), %ebp
// WIDE: movzwl %ss:8(%si), %esi
// WIDE-NEXT: int $49
// WIDE: popl %esi
// WIDE: popl %ebp
// WIDE-NEXT: popl %edi
// WIDE-LABEL: call_push:
// WIDE: pushw %ss:20(%si)
// WIDE: movzwl %ss:10(%si), %edi
// WIDE: movzwl %ss:8(%si), %esi
// WIDE-NEXT: int $49

// BASE-LABEL: call_word:
// BASE-NOT: movzwl
// BASE-NOT: pushl
// BASE: int $49
// BASE-NOT: popl
// BASE: retw

// FRAME32-LABEL: call_dword:
// FRAME32: movl %ss:12(%si), %edx
// FRAME32-NEXT: movzwl %ss:18(%si), %edi
// FRAME32-NEXT: movzwl %ss:20(%si), %ebp
// FRAME32: movzwl %ss:16(%si), %esi
// FRAME32-NEXT: int $49
// FRAME32: popl %esi
// FRAME32: popl %ebp
// FRAME32-NEXT: popl %edi
