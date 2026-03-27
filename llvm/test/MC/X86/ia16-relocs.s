// RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
// RUN: llvm-readobj -r %t.o | FileCheck %s

// Test IA-16 ELF relocations.

.text
.code16

// 16-bit absolute relocation (mov from symbol address)
movw foo, %ax

// 16-bit PC-relative relocation
callw baz

// CHECK: Relocations [
// CHECK:   Section ({{.*}}) .rel.text {
// CHECK:     R_IA16_16 foo
// CHECK:     R_IA16_PC16 baz
// CHECK:   }
// CHECK: ]
