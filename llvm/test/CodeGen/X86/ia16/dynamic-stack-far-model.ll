; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -O2 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=large -O2 -verify-machineinstrs -filetype=obj %s -o /dev/null
;
; Dynamic stack addresses are near AS2 even with 32-bit default data pointers.
; The custom action must be registered for the stack type, not the data type.
define void @dynamic_stack(i16 %size) {
  %p = alloca i8, i16 %size, align 2, addrspace(2)
  store volatile i8 42, ptr addrspace(2) %p, align 2
  ret void
}

; CHECK-LABEL: dynamic_stack:
; CHECK: subw
; CHECK: movw {{.*}}, %sp
; CHECK: movb $42, %ss:
; CHECK: retw
