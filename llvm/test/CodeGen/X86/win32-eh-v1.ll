; RUN: llc -mtriple=i686-pc-windows-msvc < %s -o %t
; RUN: FileCheck %s < %t
; RUN: FileCheck %s --check-prefix=MAP < %t

; The original VC++ 2.x handler consumes the same x86 registration node and
; map layouts as Handler3, but requires the older eight-field FuncInfo header.

declare void @may_throw_or_crash()
declare i32 @__CxxFrameHandler(...)
declare void @destroy(ptr)

%rtti.TypeDescriptor2 = type { ptr, ptr, [3 x i8] }
%eh.CatchHandlerType = type { i32, ptr }
$"\01??_R0H@8" = comdat any
@"\01??_R0H@8" = linkonce_odr global %rtti.TypeDescriptor2 { ptr null, ptr null, [3 x i8] c".H\00" }, comdat
@llvm.eh.handlertype.H.0 = private unnamed_addr constant %eh.CatchHandlerType { i32 0, ptr @"\01??_R0H@8" }, section "llvm.metadata"

define void @use_CxxFrameHandler() personality ptr @__CxxFrameHandler {
entry:
  invoke void @may_throw_or_crash()
      to label %cont unwind label %catchall
cont:
  ret void

catchall:
  %cs = catchswitch within none [label %catch] unwind to caller
catch:
  %p = catchpad within %cs [ptr null, i32 64, ptr null]
  catchret from %p to label %cont
}

; Exercise typed handler selection and a cleanup funclet in the same V1 frame.
define void @typed_catch_cleanup(ptr %obj) personality ptr @__CxxFrameHandler {
entry:
  invoke void @may_throw_or_crash()
      to label %cont unwind label %dispatch
cont:
  ret void

dispatch:
  %cs = catchswitch within none [label %catch] unwind to caller
catch:
  %p = catchpad within %cs [ptr @"\01??_R0H@8", i32 0, ptr null]
  invoke void @may_throw_or_crash() [ "funclet"(token %p) ]
      to label %caught unwind label %cleanup
caught:
  catchret from %p to label %cont

cleanup:
  %cleanup.pad = cleanuppad within %p []
  call void @destroy(ptr %obj) [ "funclet"(token %cleanup.pad) ]
  cleanupret from %cleanup.pad unwind to caller
}

; CHECK-LABEL: _use_CxxFrameHandler:
; CHECK: movl $-1, [[state:[-0-9]+]](%ebp)
; CHECK: movl $___ehhandler$use_CxxFrameHandler, {{.*}}
; CHECK: movl $0, [[state]](%ebp)
; CHECK: calll _may_throw_or_crash

; CHECK: .section .xdata,"dr"
; CHECK-NEXT: .p2align 2
; CHECK-LABEL: L__ehtable$use_CxxFrameHandler:
; CHECK-NEXT: .long 429065504
; CHECK-NEXT: .long 2
; CHECK-NEXT: .long $stateUnwindMap$use_CxxFrameHandler
; CHECK-NEXT: .long 1
; CHECK-NEXT: .long $tryMap$use_CxxFrameHandler
; CHECK-NEXT: .long 0
; CHECK-NEXT: .long 0
; CHECK-NEXT: .long 0
; CHECK-NEXT: $stateUnwindMap$use_CxxFrameHandler:

; CHECK-LABEL: ___ehhandler$use_CxxFrameHandler:
; CHECK: movl $L__ehtable$use_CxxFrameHandler, %eax
; CHECK-NEXT: jmp  ___CxxFrameHandler # TAILCALL

; MAP-NOT: CxxFrameHandler3
; MAP: dtor$
; MAP: $handlerMap$0$typed_catch_cleanup:
; MAP-NOT: CxxFrameHandler3
