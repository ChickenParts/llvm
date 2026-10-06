; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

; The unresolved expression selects the brief PC-index fixup. Resolve it to
; +129 bytes from the extension-word address to verify signed-eight overflow
; is diagnosed instead of truncating to -127.
jmp (.Lfar,%pc,%d0)
.org 131
.Lfar:

; CHECK: error:
; CHECK-SAME: out of range
