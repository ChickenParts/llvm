; RUN: llc -mtriple=i386-pc-msdosdjgpp -function-sections -data-sections < %s | FileCheck %s --check-prefix=GO32
; RUN: llc -mtriple=i686-pc-win32 -function-sections -data-sections < %s | FileCheck %s --check-prefix=WIN32

define void @cold_function() !section_prefix !0 {
entry:
  ret void
}

@read_only = constant i32 42, align 4

declare void @case0()
declare void @case1()
declare void @case2()
declare void @case3()
declare void @case4()

define void @jump_table(i32 %value) {
entry:
  switch i32 %value, label %exit [
    i32 0, label %a
    i32 1, label %b
    i32 2, label %c
    i32 3, label %d
    i32 4, label %e
  ]
a:
  tail call void @case0()
  ret void
b:
  tail call void @case1()
  ret void
c:
  tail call void @case2()
  ret void
d:
  tail call void @case3()
  ret void
e:
  tail call void @case4()
  ret void
exit:
  ret void
}

; GO32: .section{{.*}}.text.unlikely
; GO32: .section{{.*}}.rodata{{.*}}associative
; GO32: .section{{.*}}.rodata
; WIN32: .section{{.*}}.text$unlikely
; WIN32: .section{{.*}}.rdata{{.*}}associative
; WIN32: .section{{.*}}.rdata

!0 = !{!"function_section_prefix", !"unlikely"}
