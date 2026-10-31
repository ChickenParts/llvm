// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef COMPILER_RT_IA16_ASSEMBLY_H
#define COMPILER_RT_IA16_ASSEMBLY_H

// BP-relative argument offsets below are written for the historical near ABI.
// Far calls additionally push CS; local slots below BP keep the same offsets.
#ifdef __FAR_CODE__
#define IA16_ARG(offset) (offset + 2)
#define IA16_RET lretw
#define IA16_CALL(symbol) lcallw $0, $symbol
#define IA16_TEXT(symbol) .section .fartext.symbol,"ax",@progbits
#else
#define IA16_ARG(offset) offset
#define IA16_RET retw
#define IA16_CALL(symbol) callw symbol
#define IA16_TEXT(symbol) .text
#endif

#endif
