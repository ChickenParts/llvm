; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -frame-pointer=none < %s | FileCheck %s --check-prefix=OMIT
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -frame-pointer=all < %s | FileCheck %s --check-prefix=KEEP

; A stackless IA-16 function does not need BP: 8086 absolute addressing can
; access the object without a stack frame. Stack objects and interrupt entry
; frames still require BP because SP cannot be used as a memory base.

define void @leaf_absolute() nounwind {
; OMIT-LABEL: leaf_absolute:
; OMIT-NOT: pushw %bp
; OMIT-NOT: movw %sp, %bp
; OMIT: movw $1, 512
; OMIT: retw
;
; KEEP-LABEL: leaf_absolute:
; KEEP: pushw %bp
; KEEP: movw %sp, %bp
; KEEP: movw $1, 512
; KEEP: popw %bp
; KEEP: retw
  store volatile i16 1, ptr inttoptr (i16 512 to ptr), align 2
  ret void
}

define i16 @stack_argument(i16 %arg) nounwind {
; OMIT-LABEL: stack_argument:
; OMIT: pushw %bp
; OMIT: movw %sp, %bp
; OMIT: movw 4(%bp), %ax
; OMIT: popw %bp
; OMIT: retw
;
; KEEP-LABEL: stack_argument:
; KEEP: pushw %bp
; KEEP: movw %sp, %bp
; KEEP: movw 4(%bp), %ax
; KEEP: popw %bp
; KEEP: retw
  ret i16 %arg
}

define void @local_stack_object() nounwind {
; OMIT-LABEL: local_stack_object:
; OMIT: pushw %bp
; OMIT: movw %sp, %bp
; OMIT: popw %bp
; OMIT: retw
;
; KEEP-LABEL: local_stack_object:
; KEEP: pushw %bp
; KEEP: movw %sp, %bp
; KEEP: popw %bp
; KEEP: retw
  %local = alloca i16, align 2
  store i16 1, ptr %local, align 2
  ret void
}

define x86_intrcc void @interrupt_entry() nounwind {
; OMIT-LABEL: interrupt_entry:
; OMIT: pushw %bp
; OMIT: movw %sp, %bp
; OMIT: iretw
;
; KEEP-LABEL: interrupt_entry:
; KEEP: pushw %bp
; KEEP: movw %sp, %bp
; KEEP: iretw
  ret void
}

; A spill slot may be created after the reserved-register set is frozen. BP
; remains unavailable to allocation in that case, and the newly created frame
; is still addressed through BP rather than the unencodable SP base.
declare i16 @get0()
declare i16 @get1()
declare i16 @get2()
declare i16 @get3()
declare i16 @get4()
declare i16 @get5()
declare i16 @get6()
declare i16 @get7()

define i16 @spill_required() nounwind {
; OMIT-LABEL: spill_required:
; OMIT: pushw %bp
; OMIT: movw %sp, %bp
; OMIT: {{.*}}(%bp)
; OMIT-NOT: (%sp)
; OMIT: popw %bp
; OMIT: retw
;
; KEEP-LABEL: spill_required:
; KEEP: pushw %bp
; KEEP: movw %sp, %bp
; KEEP: {{.*}}(%bp)
; KEEP-NOT: (%sp)
; KEEP: popw %bp
; KEEP: retw
  %a = call i16 @get0()
  %b = call i16 @get1()
  %c = call i16 @get2()
  %d = call i16 @get3()
  %e = call i16 @get4()
  %f = call i16 @get5()
  %g = call i16 @get6()
  %h = call i16 @get7()
  %ab = add i16 %a, %b
  %cd = add i16 %c, %d
  %ef = add i16 %e, %f
  %gh = add i16 %g, %h
  %abcd = add i16 %ab, %cd
  %efgh = add i16 %ef, %gh
  %result = add i16 %abcd, %efgh
  ret i16 %result
}

; Callee-saved PUSH/POP slots are added after the frame-pointer decision. They
; must not turn a frameless function into a framed one after BP's slot has
; already been omitted, or the resulting negative allocation discards the SI
; save and the next CALL overwrites it.
declare x86_watcallcc i16 @query_register()
define x86_watcallcc i16 @save_across_call(ptr %out) nounwind {
; OMIT-LABEL: save_across_call:
; OMIT-NOT: %bp
; OMIT: pushw %si
; OMIT-NEXT: pushw %bx
; OMIT-NEXT: pushw %dx
; OMIT-NEXT: pushw %cx
; OMIT-NEXT: movw %ax, %si
; OMIT-NEXT: callw query_register
; OMIT: popw %cx
; OMIT-NEXT: popw %dx
; OMIT-NEXT: popw %bx
; OMIT-NEXT: popw %si
; OMIT-NEXT: retw
;
; KEEP-LABEL: save_across_call:
; KEEP: pushw %bp
; KEEP-NEXT: movw %sp, %bp
; KEEP-NEXT: pushw %si
; KEEP-NEXT: pushw %bx
; KEEP-NEXT: pushw %dx
; KEEP-NEXT: pushw %cx
; KEEP-NEXT: movw %ax, %si
; KEEP-NEXT: callw query_register
; KEEP: popw %cx
; KEEP-NEXT: popw %dx
; KEEP-NEXT: popw %bx
; KEEP-NEXT: popw %si
; KEEP-NEXT: popw %bp
; KEEP-NEXT: retw
  %r = call x86_watcallcc i16 @query_register()
  store i16 %r, ptr %out
  ret i16 0
}

define void @leaf_save_only() nounwind {
; OMIT-LABEL: leaf_save_only:
; OMIT-NOT: %bp
; OMIT: pushw %si
; OMIT-NEXT: #APP
; OMIT: popw %si
; OMIT-NEXT: retw
;
; KEEP-LABEL: leaf_save_only:
; KEEP: pushw %bp
; KEEP-NEXT: movw %sp, %bp
; KEEP-NEXT: pushw %si
; KEEP-NEXT: #APP
; KEEP: popw %si
; KEEP-NEXT: popw %bp
; KEEP-NEXT: retw
  call void asm sideeffect "", "~{si}"()
  ret void
}
