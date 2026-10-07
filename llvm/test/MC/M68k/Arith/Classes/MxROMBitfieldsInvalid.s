; RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s --check-prefix=INVALID

; This bounded batch supports the ROM's register-offset/register-width forms
; with address-register indirect memory. Immediate fields and other EAs remain
; unsupported here, and non-data registers are never valid field selectors.
; INVALID-COUNT-11: error:
bfins %d0, (%a0)+{%d1:%d2}
bfins %d0, -(%a0){%d1:%d2}
bfextu 4(%pc){%d0:%d1}, %d0
bfextu (%a0){%a1:%d1}, %d0
bfextu (%a0){%d0:%a1}, %d0
bfins %a0, (%a0){%d1:%d2}
bfins %d0, (%a0){1:%d2}
bfextu (%a0){%d0:32}, %d0
bfextu 4(%a0){%d0:%d1}, %d0
bfins %d0, (%a0,%d1){%d2:%d3}
bfextu (%d1){%d0:%d1}, %d0
