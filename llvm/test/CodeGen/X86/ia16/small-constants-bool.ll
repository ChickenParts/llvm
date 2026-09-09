; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s | FileCheck %s
; CHECK-LABEL: minus_one:
; CHECK-NOT: {{^[ \t]+(xor|mov|dec).*%e[a-z]+}}
; CHECK: movw $-1, %ax
; CHECK: retw
; CHECK-LABEL: boolean:
; CHECK-NOT: movzb
; CHECK-NOT: {{^[ \t]+(xor|mov|dec).*%e[a-z]+}}
; CHECK: retw

target triple = "ia16-pc-msdos"
define i16 @minus_one() minsize {
 ret i16 -1
}
define i16 @boolean(ptr %p) minsize {
 %v = load i1, ptr %p
 %r = zext i1 %v to i16
 ret i16 %r
}
