; REQUIRES: x86
; RUN: split-file %s %t
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -function-sections -data-sections -filetype=obj %t/root.ll -o %t/root.obj
; RUN: llc -mtriple=ia16-pc-none-omf -mcpu=8086 -function-sections -data-sections -filetype=obj %t/leaf.ll -o %t/leaf.obj
; RUN: ld.lld -m elf_ia16 --gc-sections -e start %t/root.obj %t/leaf.obj -o %t/out
; RUN: llvm-nm %t/out | FileCheck %s
; RUN: llvm-nm %t/out | FileCheck %s --check-prefix=DEAD
; RUN: ld.lld -m elf_ia16 --gc-sections --threads=1 -e start %t/root.obj %t/leaf.obj -o %t/one-thread
; RUN: llvm-nm %t/one-thread | FileCheck %s
; RUN: llvm-nm %t/one-thread | FileCheck %s --check-prefix=DEAD
; RUN: ld.lld -m elf_ia16 --gc-sections --why-live=leaf -e start %t/root.obj %t/leaf.obj -o %t/why-live
; RUN: llvm-nm %t/why-live | FileCheck %s
; RUN: llvm-nm %t/why-live | FileCheck %s --check-prefix=DEAD
;
; OMF FIXUPP references must participate in section GC. Cover an external
; symbol edge between objects and segment-relative function/data edges within
; an object. Every function/data object is emitted in its own OMF segment.
; CHECK-DAG: T start
; CHECK-DAG: T leaf
; CHECK-DAG: D live_data
; CHECK-DAG: D live_pointer
; DEAD-NOT: unused
;
;--- root.ll
@live_pointer = global ptr addrspace(1) @leaf
@unused_data = global i16 99

define i16 @start() {
  %fn = load volatile ptr addrspace(1), ptr @live_pointer
  %result = call i16 %fn()
  ret i16 %result
}

declare i16 @leaf()

define i16 @unused_root() {
  ret i16 13
}

;--- leaf.ll
@live_data = global i16 42

define i16 @leaf() {
  %result = load volatile i16, ptr @live_data
  ret i16 %result
}

define i16 @unused_leaf() {
  ret i16 17
}
