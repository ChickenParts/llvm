; RUN: not llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s -o /dev/null 2>&1 | FileCheck %s
; CHECK: atomic access through an IA-16 segmented data pointer is not supported

define i16 @atomic_cs(ptr addrspace(7) %p) {
  %v = atomicrmw add ptr addrspace(7) %p, i16 1 seq_cst
  ret i16 %v
}
