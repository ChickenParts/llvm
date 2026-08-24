; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

@sink16 = global i16 0, align 2
@sink32 = global i32 0, align 2
@sinkptr = global ptr null, align 2

declare m68k_rtdcc void @pascal_callee(i16, i32, ptr)

define void @caller(i16 %word, i32 %long, ptr %pointer) {
; MIR-LABEL: name: caller
; MIR: ADJCALLSTACKDOWN 10, 0
; MIR: CALLb @pascal_callee
; MIR: ADJCALLSTACKUP 10, 10
entry:
  call m68k_rtdcc void @pascal_callee(i16 %word, i32 %long, ptr %pointer)
  ret void
}

define m68k_rtdcc void @pascal_definition(i16 %word, i32 %long,
                                           ptr %pointer) {
; ASM-LABEL: pascal_definition:
; ASM: move.w (12,%sp)
; ASM: move.l (8,%sp)
; ASM: move.l (4,%sp)
; ASM: adda.l #10, %sp
; ASM: rts
entry:
  store volatile i16 %word, ptr @sink16, align 2
  store volatile i32 %long, ptr @sink32, align 2
  store volatile ptr %pointer, ptr @sinkptr, align 2
  ret void
}
