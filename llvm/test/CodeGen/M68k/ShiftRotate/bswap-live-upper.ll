; RUN: llc -mtriple=m68k-linux -mcpu=M68000 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux -mcpu=M68020 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux -mcpu=M68040 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux -mcpu=M68040 -O1 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux -mcpu=M68040 -O3 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=m68k-linux -mcpu=M68040 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=O0
; RUN: llc -mtriple=m68k-linux -mcpu=M68040 -stop-after=finalize-isel -verify-machineinstrs < %s | FileCheck %s --check-prefix=MIR

declare i32 @llvm.bswap.i32(i32)

; The original value remains live for the return while its copy is byte-swapped.
define i32 @copy_store(i32 %x, ptr %out) {
; CHECK-LABEL: copy_store:
; CHECK: move.l (8,%sp), [[SRC:%d0]]
; CHECK-NEXT: move.w [[SRC]], [[LOW:%d[1-7]]]
; CHECK-NEXT: rol.w #8, [[LOW]]
; CHECK-NEXT: move.l [[SRC]], [[FULL:%d[1-7]]]
; CHECK-NEXT: move.w [[LOW]], [[FULL]]
; CHECK-NEXT: swap [[FULL]]
; CHECK-NEXT: rol.w #8, [[FULL]]
; CHECK: move.l [[FULL]], ({{%a[0-7]}})
; CHECK: rts
; O0-LABEL: copy_store:
; O0: move.l (8,%sp), [[SRC:%d0]]
; O0-NEXT: move.w [[SRC]], [[LOW:%d[1-7]]]
; O0-NEXT: rol.w #8, [[LOW]]
; O0-NEXT: move.l [[SRC]], [[FULL:%d[1-7]]]
; O0-NEXT: move.w [[LOW]], [[FULL]]
; O0-NEXT: swap [[FULL]]
; O0-NEXT: move.w [[FULL]], [[LOW2:%d[0-7]]]
; O0-NEXT: rol.w #8, [[LOW2]]
; O0-NEXT: move.w [[LOW2]], [[FULL]]
; O0: move.l [[FULL]], ({{%a[0-7]}})
; O0: rts
; MIR-LABEL: name: copy_store
; MIR: [[IN:%[0-9]+]]:{{[a-z0-9]+}} = MOV32rp
; MIR: [[LOW:%[0-9]+]]:dr16 = COPY [[IN]].MxSubRegIndex16Lo
; MIR: [[ROT:%[0-9]+]]:dr16 = ROL16di [[LOW]], 8
; MIR: [[FULL:%[0-9]+]]:dr32 = INSERT_SUBREG [[IN]], killed [[ROT]], %subreg.MxSubRegIndex16Lo
; MIR: [[SWAP:%[0-9]+]]:dr32 = SWAP [[FULL]]
; MIR: [[LOW2:%[0-9]+]]:dr16 = COPY [[SWAP]].MxSubRegIndex16Lo
; MIR: [[ROT2:%[0-9]+]]:dr16 = ROL16di [[LOW2]], 8
; MIR: [[OUT:%[0-9]+]]:{{[a-z0-9]+}} = INSERT_SUBREG [[SWAP]], killed [[ROT2]], %subreg.MxSubRegIndex16Lo
; MIR: MOV32jr {{.*}}[[OUT]]
; MIR: $d0 = COPY [[IN]]
  %s = call i32 @llvm.bswap.i32(i32 %x)
  store volatile i32 %s, ptr %out, align 2
  ret i32 %x
}
