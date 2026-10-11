; RUN: echo '0x4e 0xf0 0x11 0x20' | llvm-mc -triple=m68k -mcpu=M68040 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=TRUNC-WORD
; RUN: echo '0x4e 0xf0 0x11 0x30 0x00 0x00' | llvm-mc -triple=m68k -mcpu=M68040 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=TRUNC-LONG
; RUN: echo '0x4e 0xf0 0x11 0x28 0x00 0x80' | llvm-mc -triple=m68k -mcpu=M68040 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=RESERVED
; RUN: echo '0x4e 0xf0 0x11 0xa0 0x00 0x80' | llvm-mc -triple=m68k -mcpu=M68040 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=BASE-SUPPRESS
; RUN: echo '0x4e 0xf0 0x11 0x21 0x00 0x80' | llvm-mc -triple=m68k -mcpu=M68040 -disassemble -show-encoding 2>&1 | FileCheck %s --check-prefix=INDIRECT

; A recognized full-format EA cannot fall back to a brief decode when its
; required base displacement bytes are missing.
; TRUNC-WORD: warning: invalid instruction encoding
; TRUNC-LONG: warning: invalid instruction encoding
; RESERVED: warning: invalid instruction encoding
; BASE-SUPPRESS: warning: invalid instruction encoding
; INDIRECT: warning: invalid instruction encoding
