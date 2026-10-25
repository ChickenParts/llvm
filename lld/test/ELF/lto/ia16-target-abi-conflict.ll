; Full and Thin LTO reject input modules compiled with different IA-16 models.
; REQUIRES: x86
; RUN: llvm-as -o %t-small.bc %S/Inputs/ia16-target-abi-small.ll
; RUN: llvm-as -o %t-tiny.bc %S/Inputs/ia16-target-abi-tiny.ll
; RUN: not ld.lld -m elf_ia16 -r -plugin-opt=mcpu=8086 %t-small.bc %t-tiny.bc -o /dev/null 2>&1 | FileCheck %s
; RUN: not ld.lld -m elf_ia16 -r -plugin-opt=thinlto -plugin-opt=mcpu=8086 %t-small.bc %t-tiny.bc -o /dev/null 2>&1 | FileCheck %s

; CHECK: linking module flags 'target-abi': IDs have conflicting values
