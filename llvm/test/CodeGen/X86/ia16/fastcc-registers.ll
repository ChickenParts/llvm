; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,NEAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,NEAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,FAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,NEAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,FAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O1 -fast-isel -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,NEAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O1 -fast-isel -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,NEAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O1 -fast-isel -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,FAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O1 -fast-isel -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,NEAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O1 -fast-isel -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,FAR

; Internal fastcc uses the IA-16 register argument sequence AX, DX, BX, CX.
define fastcc i16 @fast_pair(i16 %a, i16 %b) {
; CHECK-LABEL: fast_pair:
; CHECK:       addw %dx, %ax
; NEAR:        retw
; FAR:         lretw
  %sum = add i16 %a, %b
  ret i16 %sum
}

; A fastcc callee preserves unused argument registers. BX holds the caller's
; third incoming argument, which remains live across this two-argument call.
define fastcc i16 @fast_live_unused_arg(i16 %a, i16 %b, i16 %keep) {
; CHECK-LABEL: fast_live_unused_arg:
; CHECK-NOT:   pushw %bx
; CHECK:       {{l?callw.*fast_pair}}
; CHECK-NOT:   popw %bx
; CHECK:       addw %bx, %ax
  %sum = call fastcc i16 @fast_pair(i16 %a, i16 %b)
  %result = add i16 %sum, %keep
  ret i16 %result
}

; A mixed-width argument occupies a complete register pair after the first
; scalar argument, leaving DX available for the trailing scalar argument.
define fastcc i16 @fast_mixed(i16 %prefix, i32 %wide, i16 %suffix) {
; CHECK-LABEL: fast_mixed:
; CHECK-NOT:   (%bp)
; CHECK:       movw %bx, %ax
; CHECK:       addw %dx, %ax
; NEAR:        retw
; FAR:         lretw
  %wide16 = trunc i32 %wide to i16
  %sum = add i16 %wide16, %suffix
  ret i16 %sum
}

; If all argument registers are used, the remaining suffix is stack-passed and
; popped by the callee.
define fastcc i16 @fast_spill(i16 %a, i16 %b, i16 %c, i16 %d, i16 %e) {
; CHECK-LABEL: fast_spill:
; NEAR:        4(%bp)
; NEAR:        retw $2
; FAR:         6(%bp)
; FAR:         lretw $2
  %ab = add i16 %a, %b
  %abc = add i16 %ab, %c
  %abcd = add i16 %abc, %d
  %abcde = add i16 %abcd, %e
  ret i16 %abcde
}

; The caller pushes the spilled suffix, and the callee's RET cleanup balances
; that stack argument. The fastcc caller must not pop it a second time.
define fastcc i16 @fast_call_spill(i16 %keep) {
; CHECK-LABEL: fast_call_spill:
; CHECK:       {{l?callw.*fast_spill}}
; CHECK-NOT:   addw $2, %sp
  %sum = call fastcc i16 @fast_spill(i16 1, i16 2, i16 3, i16 4, i16 5)
  %result = add i16 %sum, %keep
  ret i16 %result
}

declare fastcc i16 @fast_far_target(i16, i16) addrspace(6)
define i16 @call_fast_far() {
; CHECK-LABEL: call_fast_far:
; CHECK-DAG:   movw $1, %ax
; CHECK-DAG:   movw $2, %dx
; CHECK:       lcallw {{.*}}fast_far_target
; NEAR-NEXT:   retw
; FAR-NEXT:    lretw
  %result = call fastcc addrspace(6) i16 @fast_far_target(i16 1, i16 2)
  ret i16 %result
}
