; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 386
section .text
global external

; A conforming ordinary IA16 function may alter these upper halves while
; retaining the word registers promised by the public calling convention.
external:
    and ebx, 0x0000ffff
    or ebx, 0x5a5a0000
    and esi, 0x0000ffff
    or esi, 0xa5a50000
    and edi, 0x0000ffff
    or edi, 0x43210000
    ret
