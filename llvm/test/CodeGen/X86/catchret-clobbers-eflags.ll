; RUN: llc -O1 -stop-after=peephole-opt -mtriple=i686-pc-windows-msvc < %s | FileCheck %s --check-prefix=PEEPHOLE

target triple = "i686-pc-windows-msvc"

declare void @may_throw() uwtable
declare void @llvm.trap()
declare i32 @yes_result() nounwind
declare i32 @no_result() nounwind
declare i32 @__CxxFrameHandler3(...)
@inside_catch = global i32 0
@marker_type = external global i8

define i32 @catchret_live_condition() personality ptr @__CxxFrameHandler3 {
entry:
  %obj = alloca ptr
  invoke void @may_throw()
          to label %normal unwind label %dispatch

normal:
  call void @llvm.trap()
  unreachable

dispatch:
  %cs = catchswitch within none [label %catch] unwind to caller

catch:
  %cp = catchpad within %cs [ptr @marker_type, i32 8, ptr %obj]
  %objp = load ptr, ptr %obj
  %value = load i32, ptr %objp
  %matches = icmp eq i32 %value, 23
  %saved = select i1 %matches, i32 1, i32 0
  store i32 %saved, ptr @inside_catch
  catchret from %cp to label %resume

resume:
  br i1 %matches, label %yes, label %no

yes:
  %yes_value = call i32 @yes_result()
  ret i32 %yes_value

no:
  %no_value = call i32 @no_result()
  ret i32 %no_value
}

; The comparison's condition is used in the catch and again after the runtime
; resumes the parent funclet. The catch return is a runtime boundary, so the
; parent must not reuse EFLAGS produced by the catch.
; PEEPHOLE-LABEL: bb.{{[0-9]+}}.resume (ehcont-target):
; PEEPHOLE: CMP32ri
; PEEPHOLE: JCC_1
