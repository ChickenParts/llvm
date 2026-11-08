; REQUIRES: x86
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small -filetype=obj %s -o %t.o
; RUN: ld.lld -m elf_ia16 --oformat=mz -e near %t.o -o %t.exe
; RUN: od -An -v -t x2 -j 6 -N 2 %t.exe | FileCheck %s --check-prefix=COUNT
; RUN: od -An -v -t x2 -j 28 -N 8 %t.exe | FileCheck %s --check-prefix=FIXUPS
; RUN: od -An -v -t x2 -j 64 -N 8 %t.exe | FileCheck %s --check-prefix=DATA
; COUNT: 0002
; FIXUPS: 0002 0001 0006 0001
; DATA: 0000 0000 0001 0000
;
; Two far code pointers require two DOS loader segment fixups. The low words
; are separately checked by the LLVM object relocation test.
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
define void @near() addrspace(1) { ret void }
define void @explicit_near() addrspace(5) { ret void }
@ptr = global ptr addrspace(3) addrspacecast (ptr addrspace(1) @near to ptr addrspace(3))
@integer = global i32 ptrtoint (ptr addrspace(3) addrspacecast (ptr addrspace(5) @explicit_near to ptr addrspace(3)) to i32)
