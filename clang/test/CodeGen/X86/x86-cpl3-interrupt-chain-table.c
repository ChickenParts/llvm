// RUN: %clang_cc1 -triple i386-none-elf -std=c23 -ffreestanding -mrelocation-model static -O2 -emit-obj %s -o %t
// RUN: llvm-objdump -s --section=.text.chain16 %t | FileCheck %s --check-prefix=TABLE16
// RUN: llvm-objdump -s --section=.text.chain32 %t | FileCheck %s --check-prefix=TABLE32
// RUN: llvm-readobj --symbols %t | FileCheck %s --check-prefix=SIZES
// REQUIRES: x86-registered-target

#include <x86interruptintrin.h>

[[clang::x86_cpl3_interrupt_chain_table16(0x31), gnu::section(".text.chain16")]]
void chain16(void) {}

[[clang::x86_cpl3_interrupt_chain_table32(0x31), gnu::section(".text.chain32")]]
void chain32(void) {}

// TABLE16: 0000 6a00eb7c 6a01eb78
// TABLE16: 0080 cd31e801 00cfc202 006a20eb
// TABLE32: 0000 6a00eb7c 6a01eb78
// TABLE32: 0080 cd31e801 000000cf c204006a
// SIZES: Name: chain16
// SIZES: Size: 1096
// SIZES: Name: chain32
// SIZES: Size: 1112
