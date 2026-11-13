//===-- mulsi3.S - M68k 32-bit multiply ----------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Return the low 32 bits of the product, using only 68000 instructions.
// D0/D1/A0 are caller-saved in the M68k C ABI; SP and all other registers
// remain untouched. The same modulo-2^32 product works for signed operands.
//===----------------------------------------------------------------------===//

#include "../assembly.h"

        .text
        .globl  SYMBOL_NAME(__mulsi3)
#ifdef VISIBILITY_HIDDEN
        HIDDEN(SYMBOL_NAME(__mulsi3))
#endif
#ifdef __ELF__
        .type   SYMBOL_NAME(__mulsi3),@function
#endif
SYMBOL_NAME(__mulsi3):
#ifdef __ELF__
        // No stack or callee-save changes occur in this leaf. Specify the
        // GNU M68k return column explicitly, including on older assemblers.
        .cfi_startproc simple
        .cfi_return_column 24
        .cfi_def_cfa 15, 4
        .cfi_offset 24, -4
#endif
        move.l  (4,%sp), %a0
        move.l  (8,%sp), %d1
        moveq   #0, %d0
.Lloop:
        lsr.l   #1, %d1
        bcc     .Lskip
        add.l   %a0, %d0
.Lskip:
        adda.l  %a0, %a0
        tst.l   %d1
        bne     .Lloop
        rts
#ifdef __ELF__
        .cfi_endproc
#endif
END_COMPILERRT_FUNCTION(__mulsi3)
NO_EXEC_STACK_DIRECTIVE
