; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 %s -o %t.s
; RUN: FileCheck %s --check-prefix=ASM < %t.s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -filetype=obj %s -o %t.o
; RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=ELF
; RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj %t.s -o %t.roundtrip.o
; RUN: llvm-readobj -r %t.roundtrip.o | FileCheck %s --check-prefix=ELF
; RUN: llc -mtriple=ia16-pc-msdos-omf -mcpu=8086 -O0 -filetype=obj %s -o %t.omf
; RUN: llvm-readobj -r %t.omf | FileCheck %s --check-prefix=OMF

; A far global can be in a segment other than DS. Both words of its address
; must come from relocations, including when i32 is an illegal register type.
target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i32:16-i64:16-f32:16-f64:16-n8:16-a:16-S16"
@far_object = external addrspace(3) global [16 x i16]

; ASM-LABEL: address:
; ASM-NOT: %ds
; ASM-DAG: far_object
; ASM-DAG: far_object!"@SEG16
; ASM: retw
; ELF-DAG: R_386_SEG16 far_object!
; ELF: R_386_16 far_object
; ELF-NEXT: {{.*}}R_386_SUB16 far_object!
; OMF: Location: 2
; OMF: Target: far_object
; OMF: Location: 1
; OMF: Target: far_object
define ptr addrspace(3) @address() {
  ret ptr addrspace(3) getelementptr ([16 x i16], ptr addrspace(3) @far_object, i16 0, i16 3)
}

define void @write(i16 %v) {
  store volatile i16 %v, ptr addrspace(3) @far_object, align 2
  ret void
}
