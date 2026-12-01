; REQUIRES: x86-registered-target
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -verify-machineinstrs -o - %s | FileCheck %s --check-prefix=ASM
; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=8086 -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=CPU

declare void @llvm.x86.ia16.firmware.farcall32.stack(i16)

define void @call() {
entry:
  call void @llvm.x86.ia16.firmware.farcall32.stack(i16 0)
  ret void
}

; ASM-LABEL: call:
; ASM: pushfw
; ASM-NEXT: cli
; ASM: iretw
; CPU: IA16 far procedure call requires ISA-386
