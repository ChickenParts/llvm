; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 < %s | FileCheck %s

;; ============================================================
;; __pascal (x86_pascal16cc): L-to-R push, callee cleanup
;; ============================================================

; Callee side: first arg at highest offset, last arg at lowest
; Pascal L-to-R push: %a pushed first (highest addr), %c pushed last (lowest)
;   %c at [bp+4], %b at [bp+6], %a at [bp+8]
define x86_pascal16cc i16 @pascal_add(i16 %a, i16 %b, i16 %c) #0 {
; CHECK-LABEL: pascal_add:
; CHECK:       pushw %bp
; CHECK-NEXT:  .cfi_def_cfa_offset 4
; CHECK-NEXT:  .cfi_offset %ebp, -4
; CHECK-NEXT:  movw %sp, %bp
; CHECK:       8(%bp)
; CHECK:       6(%bp)
; CHECK:       4(%bp)
; Callee cleanup: retw $6 (3 args * 2 bytes)
; CHECK:       retw $6
  %ab = add i16 %a, %b
  %abc = add i16 %ab, %c
  ret i16 %abc
}

; Caller side for pascal: callee cleans up stack
declare x86_pascal16cc i16 @pascal_extern(i16, i16)
define i16 @call_pascal() #0 {
; CHECK-LABEL: call_pascal:
; CHECK:       callw pascal_extern
; CHECK:       retw
  %r = call x86_pascal16cc i16 @pascal_extern(i16 10, i16 20)
  ret i16 %r
}

;; ============================================================
;; __stdcall (x86_stdcall16cc): R-to-L push, callee cleanup
;; ============================================================

; Stdcall: same R-to-L layout as cdecl, %a at [bp+4], %b at [bp+6]
define x86_stdcall16cc i16 @stdcall_add(i16 %a, i16 %b) #0 {
; CHECK-LABEL: stdcall_add:
; CHECK:       pushw %bp
; CHECK:       movw %sp, %bp
; CHECK:       4(%bp)
; CHECK:       6(%bp)
; Callee cleanup: retw $4 (2 args * 2 bytes)
; CHECK:       retw $4
  %r = add i16 %a, %b
  ret i16 %r
}

declare x86_stdcall16cc i16 @stdcall_extern(i16, i16)
define i16 @call_stdcall() #0 {
; CHECK-LABEL: call_stdcall:
; CHECK:       callw stdcall_extern
; CHECK:       retw
  %r = call x86_stdcall16cc i16 @stdcall_extern(i16 10, i16 20)
  ret i16 %r
}

;; ============================================================
;; __watcall (x86_watcallcc): first 4 args in AX,DX,BX,CX
;; ============================================================

; Callee: 4 args all in registers, no stack access needed
define x86_watcallcc i16 @watcall_add(i16 %a, i16 %b, i16 %c, i16 %d) #0 {
; CHECK-LABEL: watcall_add:
; Args come in AX, DX, BX, CX — add them all
; CHECK:       addw %dx, %ax
; CHECK:       retw
  %ab = add i16 %a, %b
  %abc = add i16 %ab, %c
  %abcd = add i16 %abc, %d
  ret i16 %abcd
}

; Caller: first 4 args in regs, 5th on stack
declare x86_watcallcc i16 @watcall_extern(i16, i16, i16, i16, i16)
define i16 @call_watcall() #0 {
; CHECK-LABEL: call_watcall:
; Argument materialization may be scheduled in either order. The fifth
; argument occupies exactly one word on the stack.
; CHECK-DAG:   movw $5, [[FIFTH:%[a-z]+]]
; CHECK-DAG:   movw $1, %ax
; CHECK-DAG:   movw $2, %dx
; CHECK-DAG:   movw $3, %bx
; CHECK-DAG:   movw $4, %cx
; CHECK:       pushw [[FIFTH]]
; CHECK:       callw watcall_extern
; CHECK:       retw
  %r = call x86_watcallcc i16 @watcall_extern(i16 1, i16 2, i16 3, i16 4, i16 5)
  ret i16 %r
}

; Watcall with only register args (no stack cleanup needed)
define x86_watcallcc i16 @watcall_regs_only(i16 %a, i16 %b) #0 {
; CHECK-LABEL: watcall_regs_only:
; Args in AX, DX
; CHECK:       addw %dx, %ax
; Plain retw (no callee stack pop since no stack args)
; CHECK:       retw
; CHECK-NOT:   retw $
  %r = add i16 %a, %b
  ret i16 %r
}

; Watcall with 5 args: 4 in regs, 1 on stack, callee pops stack arg
define x86_watcallcc i16 @watcall_five(i16 %a, i16 %b, i16 %c, i16 %d, i16 %e) #0 {
; CHECK-LABEL: watcall_five:
; CHECK:       pushw %bp
; CHECK:       movw %sp, %bp
; 5th arg on stack at [bp+4]
; CHECK:       4(%bp)
; Callee pops 2 bytes (1 stack arg)
; CHECK:       retw $2
  %ab = add i16 %a, %b
  %abc = add i16 %ab, %c
  %abcd = add i16 %abc, %d
  %abcde = add i16 %abcd, %e
  ret i16 %abcde
}

;; ============================================================
;; Return value: i32 in DX:AX for all conventions
;; ============================================================

define x86_pascal16cc i32 @pascal_ret32() #0 {
; CHECK-LABEL: pascal_ret32:
; 65538 = 0x10002: lo=2 in AX, hi=1 in DX
; CHECK:       movw $2, %ax
; CHECK:       movw $1, %dx
; CHECK:       retw
  ret i32 65538
}

define x86_stdcall16cc i32 @stdcall_ret32() #0 {
; CHECK-LABEL: stdcall_ret32:
; CHECK:       movw $2, %ax
; CHECK:       movw $1, %dx
; CHECK:       retw
  ret i32 65538
}

define x86_watcallcc i32 @watcall_ret32() #0 {
; CHECK-LABEL: watcall_ret32:
; CHECK:       movw $2, %ax
; CHECK:       movw $1, %dx
; CHECK:       retw
  ret i32 65538
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
