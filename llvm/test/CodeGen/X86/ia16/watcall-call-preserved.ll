; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -fast-isel=false < %s | FileCheck %s

; A WatCall callee preserves unused argument registers. A caller that passes
; only AX/DX must therefore keep BX/CX live through the call without saving
; them. Keep the frame pointer here to make clear it is independent of the
; redundant call-preservation saves. FastISel does not lower WatCall calls and
; falls back to SelectionDAG.
declare x86_watcallcc i16 @svc_watcall(i16, i16)
declare x86_watcallcc i16 @svc_watcall_far(i16, i16) addrspace(6)
declare x86_watcallcc i16 @svc_watcall3(i16, i16, i16)
declare x86_watcallcc i16 @svc_watcall_zero()
declare x86_watcallcc i16 @svc_watcall_dx() "watcom_value_dx"
@indirect_watcall_target = external global ptr addrspace(1)

define x86_watcallcc i16 @bridge_watcall_near(i16 %a, i16 %b) #0 {
; CHECK-LABEL: bridge_watcall_near:
; CHECK:       pushw %bp
; CHECK:       movw %sp, %bp
; CHECK-NOT:   pushw %bx
; CHECK-NOT:   pushw %cx
; CHECK:       callw svc_watcall
; CHECK-NOT:   popw %cx
; CHECK-NOT:   popw %bx
; CHECK:       popw %bp
  %r = call x86_watcallcc i16 @svc_watcall(i16 %a, i16 %b)
  ret i16 %r
}

define x86_watcallcc i16 @bridge_watcall_far(i16 %a, i16 %b) #0 {
; CHECK-LABEL: bridge_watcall_far:
; CHECK:       pushw %bp
; CHECK:       movw %sp, %bp
; CHECK-NOT:   pushw %bx
; CHECK-NOT:   pushw %cx
; CHECK:       lcallw {{.*}}svc_watcall_far
; CHECK-NOT:   popw %cx
; CHECK-NOT:   popw %bx
; CHECK:       popw %bp
  %r = call x86_watcallcc addrspace(6) i16 @svc_watcall_far(i16 %a, i16 %b)
  ret i16 %r
}

; AX is the ordinary no-argument result register. The call must clobber it in
; the dynamic mask so the incoming argument stays out of AX until after call.
define x86_watcallcc i16 @bridge_watcall_ax_result(i16 %a) #0 {
; CHECK-LABEL: bridge_watcall_ax_result:
; CHECK:       movw %ax, [[AXLIVE:%[a-z]+]]
; CHECK:       callw svc_watcall_zero
; CHECK:       addw [[AXLIVE]], %ax
  %r = call x86_watcallcc i16 @svc_watcall_zero()
  %sum = add i16 %r, %a
  ret i16 %sum
}

; The Watcom [dx] result extension must also be treated as a return-register
; clobber. The second incoming argument arrives in DX and remains live here.
define x86_watcallcc i16 @bridge_watcall_dx_result(i16 %a, i16 %b) #0 {
; CHECK-LABEL: bridge_watcall_dx_result:
; CHECK:       movw %dx, [[DXLIVE:%[a-z]+]]
; CHECK:       callw svc_watcall_dx
; CHECK:       addw %dx, [[DXLIVE]]
  %r = call x86_watcallcc i16 @svc_watcall_dx()
  %sum = add i16 %r, %b
  ret i16 %sum
}

; BX is used for the third outgoing argument and is therefore caller-clobbered.
; The third value is also used after the call, so it must move out of BX first.
define x86_watcallcc i16 @bridge_watcall_live_third(i16 %a, i16 %b,
                                                    i16 %c) #0 {
; CHECK-LABEL: bridge_watcall_live_third:
; CHECK:       movw %bx, [[LIVE:%[a-z]+]]
; CHECK:       callw svc_watcall3
; CHECK:       addw [[LIVE]], %ax
  %r = call x86_watcallcc i16 @svc_watcall3(i16 %a, i16 %b, i16 %c)
  %sum = add i16 %r, %c
  ret i16 %sum
}

; The same dynamic mask applies to an indirect WatCall. BX is not used by the
; callee call and remains live in the caller across the indirect call.
define x86_watcallcc i16 @bridge_watcall_indirect(i16 %a, i16 %b,
                                                  i16 %c) #0 {
; CHECK-LABEL: bridge_watcall_indirect:
; CHECK:       pushw %bp
; CHECK:       movw %sp, %bp
; CHECK-NOT:   pushw %si
; CHECK-NOT:   pushw %cx
; CHECK:       callw *indirect_watcall_target
; CHECK-NOT:   popw %cx
; CHECK-NOT:   popw %si
; CHECK:       addw %bx, %ax
; CHECK:       popw %bp
  %fn = load ptr addrspace(1), ptr @indirect_watcall_target
  %r = call x86_watcallcc addrspace(1) i16 %fn(i16 %a, i16 %b)
  %sum = add i16 %r, %c
  ret i16 %sum
}

attributes #0 = { nounwind "frame-pointer"="all" "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
