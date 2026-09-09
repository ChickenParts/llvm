; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.obj
;
; Port I/O must expose DX and AL/AX constraints before register allocation.
declare i8 @llvm.x86.inb(i16)
declare i16 @llvm.x86.inw(i16)
declare void @llvm.x86.outb(i16, i8)
declare void @llvm.x86.outw(i16, i16)

define void @debug_exit() nounwind {
; CHECK-LABEL: debug_exit:
; CHECK-DAG: movw $244, %dx
; CHECK-DAG: movb $16, %al
; CHECK: outb %al, %dx
; CHECK: retw
  call void @llvm.x86.outb(i16 244, i8 16)
  ret void
}

define i8 @read_byte(i16 %port) nounwind {
; CHECK-LABEL: read_byte:
; CHECK: movw {{.*}}, %dx
; CHECK: inb %dx, %al
; CHECK: retw
  %value = call i8 @llvm.x86.inb(i16 %port)
  ret i8 %value
}

define i16 @read_word(i16 %port) nounwind {
; CHECK-LABEL: read_word:
; CHECK: movw {{.*}}, %dx
; CHECK: inw %dx, %ax
; CHECK: retw
  %value = call i16 @llvm.x86.inw(i16 %port)
  ret i16 %value
}

define void @write_word(i16 %port, i16 %value) nounwind {
; CHECK-LABEL: write_word:
; CHECK-DAG: movw {{.*}}, %dx
; CHECK-DAG: movw {{.*}}, %ax
; CHECK: outw %ax, %dx
; CHECK: retw
  call void @llvm.x86.outw(i16 %port, i16 %value)
  ret void
}

define i16 @preserve_value(i16 %port, i16 %live) nounwind {
; CHECK-LABEL: preserve_value:
; CHECK: inw %dx, %ax
; CHECK: addw
; CHECK: retw
  %value = call i16 @llvm.x86.inw(i16 %port)
  %sum = add i16 %live, %value
  ret i16 %sum
}

; Watcall arrives with the port in AX and the value in DX, requiring a swap.
define x86_watcallcc void @crossed_word(i16 %port, i16 %value) nounwind {
; CHECK-LABEL: crossed_word:
; CHECK: outw %ax, %dx
; CHECK: retw
  call void @llvm.x86.outw(i16 %port, i16 %value)
  ret void
}
