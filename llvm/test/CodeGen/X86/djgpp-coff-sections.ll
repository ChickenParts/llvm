; RUN: llc -mtriple=i386-pc-msdosdjgpp -function-sections -data-sections < %s | FileCheck %s --check-prefix=GO32
; RUN: llc -mtriple=i686-pc-win32 -function-sections -data-sections < %s | FileCheck %s --check-prefix=WIN32

define void @cold_function() !section_prefix !0 {
entry:
  ret void
}

@read_only = constant i32 42, align 4

; GO32: .section{{.*}}.text.unlikely
; GO32: .section{{.*}}.rodata
; WIN32: .section{{.*}}.text$unlikely
; WIN32: .section{{.*}}.rdata

!0 = !{!"function_section_prefix", !"unlikely"}
