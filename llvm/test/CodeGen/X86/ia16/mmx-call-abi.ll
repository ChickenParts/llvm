; RUN: llc -mtriple=ia16-none-elf -mcpu=pentium-mmx -O1 \
; RUN:   -verify-machineinstrs < %s | grep -v '\.cfi_' | FileCheck %s
;
; Public __m64 is represented as <1 x i64> in IR.  A one-element vector is
; scalarized before calling-convention assignment, after which IA-16's normal
; illegal-i64 split supplies four little-endian 16-bit ABI words.  MM0-MM7 are
; never argument or return registers in the C ABI.

define <1 x i64> @mmx_return_constant() {
; CHECK-LABEL: mmx_return_constant:
; CHECK-DAG:   movw $1, %ax
; CHECK-DAG:   movw $2, %dx
; CHECK-DAG:   movw $3, %cx
; CHECK-DAG:   movw $4, %bx
; CHECK-NOT:   %mm
; CHECK-NOT:   %xmm
; CHECK:       retw
  ret <1 x i64> <i64 1125912791875585>
}

define <1 x i64> @mmx_identity(<1 x i64> %value) {
; CHECK-LABEL: mmx_identity:
; CHECK-NOT:   %mm
; CHECK-NOT:   %xmm
; CHECK:       retw
  ret <1 x i64> %value
}

declare <1 x i64> @mmx_external(<1 x i64>)

define <1 x i64> @mmx_forward(<1 x i64> %value) {
; CHECK-LABEL: mmx_forward:
; CHECK:       callw mmx_external
; CHECK-NOT:   %mm
; CHECK-NOT:   %xmm
; CHECK:       retw
  %result = call <1 x i64> @mmx_external(<1 x i64> %value)
  ret <1 x i64> %result
}
