; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small -O0 -stop-after=finalize-isel -verify-machineinstrs < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=ASM
; RUN: not --crash llc -mtriple=i386-unknown-elf -O0 < %s -o /dev/null 2>&1 | FileCheck %s --check-prefix=NON-IA16

target triple = "ia16-none-elf"

declare i16 @llvm.x86.ia16.call.on.stack(ptr addrspace(2), i16)

define i16 @invoke(ptr addrspace(2) %record, i16 %context) {
entry:
  %result = call i16 @llvm.x86.ia16.call.on.stack(ptr addrspace(2) %record,
                                                    i16 %context)
  ret i16 %result
}

; MIR-LABEL: name: invoke
; MIR: IA16_CALL_ON_STACK

; ASM-LABEL: invoke:
; ASM: pushfw
; ASM-NEXT: cli
; ASM: pushw %ss:(%si)
; ASM-NEXT: pushw %ss:2(%si)
; ASM-NEXT: pushw %ss:4(%si)
; ASM-NEXT: pushw %ss:6(%si)
; ASM-NEXT: pushw %ss:8(%si)
; ASM: movw %ss, %si
; ASM-NEXT: movw %sp, %di
; ASM-NEXT: movw %si, %es
; ASM-NEXT: movw %es:8(%di), %dx
; ASM-NEXT: movw %es:6(%di), %cx
; ASM: movw %cx, %ss
; ASM-NEXT: movw %dx, %sp
; ASM: pushw %es:2(%di)
; ASM-NEXT: pushw %es:(%di)
; ASM: lcallw *%ss:(%si)
; ASM-NEXT: cli
; ASM: popfw

; NON-IA16: llvm.x86.ia16.call.on.stack requires an IA16 target
