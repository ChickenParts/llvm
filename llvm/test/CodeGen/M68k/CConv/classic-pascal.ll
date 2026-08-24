; RUN: llc -mtriple=m68k-apple-classic -stop-after=finalize-isel -o - %s \
; RUN:   | FileCheck --check-prefix=MIR %s
; RUN: llc -mtriple=m68k-apple-classic -o - %s \
; RUN:   | FileCheck --check-prefix=ASM %s

@sink8 = global i8 0, align 1
@sink16 = global i16 0, align 2
@sink32 = global i32 0, align 2
@sinkptr = global ptr null, align 2

declare m68k_rtdcc void @pascal_callee(i16, i32, ptr)
declare m68k_rtdcc void @pascal_byte_callee(i8)

define void @caller(i16 %word, i32 %long, ptr %pointer) {
; MIR-LABEL: name: caller
; MIR: ADJCALLSTACKDOWN 10, 0
; MIR: CALLb @pascal_callee
; MIR: ADJCALLSTACKUP 10, 10
entry:
  call m68k_rtdcc void @pascal_callee(i16 %word, i32 %long, ptr %pointer)
  ret void
}

define void @caller_byte(i8 %byte) {
; MIR-LABEL: name: caller_byte
; MIR: ADJCALLSTACKDOWN 2, 0
; MIR: CALLb @pascal_byte_callee
; MIR: ADJCALLSTACKUP 2, 2
entry:
  call m68k_rtdcc void @pascal_byte_callee(i8 %byte)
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

define m68k_rtdcc void @pascal_byte_definition(i8 %byte) {
; ASM-LABEL: pascal_byte_definition:
; ASM: move.b (5,%sp)
; ASM: adda.l #2, %sp
; ASM: rts
entry:
  store volatile i8 %byte, ptr @sink8, align 1
  ret void
}
