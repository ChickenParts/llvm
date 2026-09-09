; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=large -filetype=obj %s -o %t.o
; RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=ELF
; RUN: llvm-objdump -s --section=.data %t.o | FileCheck %s --check-prefix=BYTES
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=large %s -o %t.s
; RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t.s -o %t.roundtrip.o
; RUN: llvm-readobj -r %t.roundtrip.o | FileCheck %s --check-prefix=ELF
; RUN: llvm-objdump -s --section=.data %t.roundtrip.o | FileCheck %s --check-prefix=BYTES
; RUN: llc -mtriple=ia16-pc-msdos-omf -mcpu=8086 -target-abi=large -filetype=obj %s -o %t.omf
; RUN: llvm-readobj -r %t.omf | FileCheck %s --check-prefix=OMF
; RUN: llvm-objdump -s --section=.data %t.omf | FileCheck %s --check-prefix=OMF-BYTES

; Explicit and default far pointers need offset/base relocations, including
; nested aggregate fields. Null and inttoptr constants retain their packed bits.
target datalayout = "e-m:e-p:32:16-p1:32:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i32:16-i64:16-f32:16-f64:16-n8:16-a:16-S16"
@far_object = external addrspace(3) global [16 x i16]
@default_object = external global [16 x i16]
declare void @far_function() addrspace(1)
@far_pointer = global ptr addrspace(3) getelementptr ([16 x i16], ptr addrspace(3) @far_object, i16 0, i16 3)
@pointer_array = global [3 x ptr] [ptr getelementptr ([16 x i16], ptr @default_object, i16 0, i16 -1), ptr null, ptr inttoptr (i32 305419896 to ptr)]
@far_code = global ptr addrspace(1) @far_function

; ELF: 0x0 R_386_16 far_object
; ELF-NEXT: 0x0 R_386_SUB16 far_object!
; ELF-NEXT: 0x2 R_386_SEG16 far_object!
; ELF-NEXT: 0x4 R_386_16 default_object
; ELF-NEXT: 0x4 R_386_SUB16 default_object!
; ELF-NEXT: 0x6 R_386_SEG16 default_object!
; ELF-NEXT: 0x10 R_386_16 far_function
; ELF-NEXT: 0x10 R_386_SUB16 far_function!
; ELF-NEXT: 0x12 R_386_SEG16 far_function!
; BYTES: Contents of section .data:
; BYTES-NEXT: 0000 06000000 feff0000 00000000 78563412
; BYTES-NEXT: 0010 00000000
; OMF: Offset: 0x0
; OMF-NEXT: Location: 1
; OMF: Target: far_object
; OMF-NEXT: Displacement: 0x6
; OMF: Offset: 0x2
; OMF-NEXT: Location: 2
; OMF: Target: far_object
; OMF: Offset: 0x4
; OMF-NEXT: Location: 1
; OMF: Target: default_object
; OMF-NEXT: Displacement: 0xFFFFFFFE
; OMF: Offset: 0x6
; OMF-NEXT: Location: 2
; OMF: Target: default_object
; OMF: Offset: 0x10
; OMF-NEXT: Location: 1
; OMF: Target: far_function
; OMF: Offset: 0x12
; OMF-NEXT: Location: 2
; OMF: Target: far_function

; OMF stores symbolic displacements in FIXUPP; relocated LEDATA fields are zero.
; OMF-BYTES: Contents of section .data:
; OMF-BYTES-NEXT: 0000 00000000 00000000 00000000 78563412
; OMF-BYTES-NEXT: 0010 00000000
