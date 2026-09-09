; RUN: llc -mtriple=ia16-pc-msdos-omf -mcpu=8086 -O0 -filetype=obj \
; RUN:   %s -o %t.o
; RUN: llvm-readobj --file-headers %t.o | FileCheck %s
;
; OMF is a static object format with no DSO preemption model. Before
; it was admitted by TargetMachine::shouldAssumeDSOLocal, an ordinary
; IA-16 OMF reference to a non-dso_local GlobalValue hit its terminal
; ELF/Wasm/XCOFF assertion during instruction selection.

target triple = "ia16-pc-msdos-omf"

@local_data = global i16 7, align 2

define i16 @local_callee(i16 %value) {
  %sum = add i16 %value, 1
  ret i16 %sum
}

define i16 @caller(i16 %value) {
  %loaded = load i16, ptr @local_data, align 2
  %called = call i16 @local_callee(i16 %value)
  %sum = add i16 %loaded, %called
  ret i16 %sum
}

; CHECK: Format: OMF-i86
