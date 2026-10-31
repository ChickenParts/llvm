// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Deliberately vary incoming SP; the ABI promises only two-byte alignment.
 .arch i8086
 .code16
 .section .text.start,"ax",@progbits
 .globl _start
_start:
 pushw %ss
 popw %ds
 movw %sp, %bp
 xorw %di, %di
.Lresidue:
 movw %bp, %sp
 andw $-8, %sp
 subw %di, %sp
 movw $0x7788, %ax
 pushw %ax
 movw $0x5566, %ax
 pushw %ax
 movw $0x3344, %ax
 pushw %ax
 movw $0x1122, %ax
 pushw %ax
#ifdef __FAR_CODE__
 lcallw $0, $identity
#else
 callw identity
#endif
 addw $8, %sp
 cmpw $0x1122, %ax
 jne .Lfail
 cmpw $0x3344, %dx
 jne .Lfail
 cmpw $0x5566, %cx
 jne .Lfail
 cmpw $0x7788, %bx
 jne .Lfail
 addw $2, %di
 cmpw $8, %di
 jne .Lresidue
 movw %bp, %sp
 movw $pass, %dx
 movw $5, %cx
 movw $1, %bx
 movw $0x4000, %ax
 int $0x21
 movw $0x4c00, %ax
 int $0x21
.Lfail:
 movw %bp, %sp
 movw $fail, %dx
 movw $5, %cx
 movw $1, %bx
 movw $0x4000, %ax
 int $0x21
 movw $0x4c01, %ax
 int $0x21
 .section .data,"aw",@progbits
pass: .ascii "PASS\n"
fail: .ascii "FAIL\n"
