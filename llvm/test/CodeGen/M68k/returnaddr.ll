; RUN: llc -mtriple=m68k < %s | FileCheck %s

;; Before RETURNADDR/FRAMEADDR were lowered, neither of these reached the
;; assembler: with no setOperationAction for the nodes, ISel recursed on the
;; unhandled node until the stack died, so clang SEGFAULTed on any use of
;; __builtin_return_address or __builtin_frame_address.
;;
;; `link %a6, #N` pushes the caller's frame pointer and points %a6 at it, so
;; [%a6 + 0] is the next frame pointer in the chain and [%a6 + 4] is the return
;; address of the current frame.

declare ptr @llvm.returnaddress(i32)
declare ptr @llvm.frameaddress(i32)

define ptr @ret0() nounwind {
; CHECK-LABEL: ret0:
; CHECK:       link.w %a6, #0
;; depth 0: the return address sits one pointer above our own frame pointer.
; CHECK:       move.l (4,%a6), %a0
; CHECK:       unlk %a6
entry:
  %0 = call ptr @llvm.returnaddress(i32 0)
  ret ptr %0
}

define ptr @ret2() nounwind {
; CHECK-LABEL: ret2:
; CHECK:       link.w %a6, #0
;; depth 2: walk two links of the frame chain, then take that frame's return
;; address.  Two loads for the walk, one for the address itself.
; CHECK:       move.l (%a6), %a0
; CHECK:       move.l (%a0), %a0
; CHECK:       move.l (4,%a0), %a0
; CHECK:       unlk %a6
entry:
  %0 = call ptr @llvm.returnaddress(i32 2)
  ret ptr %0
}

define ptr @frame0() nounwind {
; CHECK-LABEL: frame0:
; CHECK:       link.w %a6, #0
;; depth 0 is the frame pointer itself -- no load at all.
; CHECK:       move.l %a6, %a0
; CHECK:       unlk %a6
entry:
  %0 = call ptr @llvm.frameaddress(i32 0)
  ret ptr %0
}

define ptr @frame1() nounwind {
; CHECK-LABEL: frame1:
; CHECK:       link.w %a6, #0
; CHECK:       move.l (%a6), %a0
; CHECK:       unlk %a6
entry:
  %0 = call ptr @llvm.frameaddress(i32 1)
  ret ptr %0
}

;; Taking either address must FORCE a frame pointer: M68kFrameLowering's
;; hasFPImpl() keys on MFI.isFrameAddressTaken(), and the chain walk above is
;; meaningless without a real %a6.  A leaf function that takes neither keeps its
;; frame elided, which is what makes the link/unlk above evidence rather than
;; decoration.
define i32 @leaf_keeps_no_frame(i32 %x) nounwind {
; CHECK-LABEL: leaf_keeps_no_frame:
; CHECK-NOT:   link
; CHECK-NOT:   %a6
entry:
  %0 = add i32 %x, 1
  ret i32 %0
}
