; RUN: split-file %s %t
; RUN: not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 %t/missing.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MISSING
; RUN: not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 %t/convention.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=CONVENTION
; RUN: not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 %t/dynamic.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=DYNAMIC
; RUN: not --crash llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 %t/twice.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=TWICE
; MISSING: requires bottom, top, and scratch linker symbols
; CONVENTION: requires interrupt or saved-register far callback calling convention
; DYNAMIC: does not support dynamic stack allocation or stack switching
; TWICE: does not support setjmp or returns-twice calls

;--- missing.ll
target triple = "ia16-pc-msdos"

define x86_intrcc void @handler(ptr addrspace(2) byref([3 x i16]) %frame) #0 {

  ret void
}
attributes #0 = { nounwind "ia16-private-stack"  }

;--- convention.ll
target triple = "ia16-pc-msdos"

define void @handler(ptr addrspace(2) byref([3 x i16]) %frame) #0 {

  ret void
}
attributes #0 = { nounwind "ia16-private-stack" "ia16-private-stack-bottom"="bottom" "ia16-private-stack-top"="top" "ia16-private-stack-scratch"="scratch" }

;--- dynamic.ll
target triple = "ia16-pc-msdos"
@count = external global i16
declare void @use(ptr addrspace(2)) nounwind
define x86_intrcc void @handler(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
  %n = load volatile i16, ptr @count
  %a = alloca i8, i16 %n, align 2, addrspace(2)
  call void @use(ptr addrspace(2) %a)
  ret void
}
attributes #0 = { nounwind "ia16-private-stack" "ia16-private-stack-bottom"="bottom" "ia16-private-stack-top"="top" "ia16-private-stack-scratch"="scratch" }

;--- twice.ll
target triple = "ia16-pc-msdos"
declare i16 @save() nounwind returns_twice
define x86_intrcc void @handler(ptr addrspace(2) byref([3 x i16]) %frame) #0 {
  %v = call i16 @save()
  ret void
}
attributes #0 = { nounwind "ia16-private-stack" "ia16-private-stack-bottom"="bottom" "ia16-private-stack-top"="top" "ia16-private-stack-scratch"="scratch" }
