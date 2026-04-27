; Verify that IA-16 codegen does NOT emit the 32-bit accumulator-absolute
; MOV forms (which require a 0x67 address-size override prefix and a
; 4-byte displacement field). Those byte sequences crash at runtime when
; the linker patches the 4-byte slot with a 16-bit segment offset and
; the duplicated halves are interpreted as a 32-bit moffs.
;
; The fix is in X86::optimizeMOV: in 16-bit code, rewrite MOV*mr/MOV*rm
; to the *o16a/*ao16 forms (16-bit address, no AdSize prefix), not the
; *o32a/*ao32 forms.

; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O1 -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --triple=ia16 %t.o | FileCheck %s

@p = internal global i16 0

define i16 @load_p() {
; CHECK-LABEL: <load_p>:
; The accumulator load must be `a1 xx xx` (3 bytes), NOT `67 a1 xx xx xx xx`.
; CHECK-NOT: 67 a1
; CHECK:     a1
  %v = load i16, ptr @p
  ret i16 %v
}

define void @store_p(i16 %x) {
; CHECK-LABEL: <store_p>:
; The accumulator store must be `a3 xx xx` (3 bytes), NOT `67 a3 xx xx xx xx`.
; CHECK-NOT: 67 a3
; CHECK:     a3
  store i16 %x, ptr @p
  ret void
}
