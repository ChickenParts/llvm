; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68020 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68060 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=OLD
; CHECK: R_68K_GOTPCREL32 _GLOBAL_OFFSET_TABLE_
; OLD: R_68K_GOTPCREL16 _GLOBAL_OFFSET_TABLE_

@x = internal global i32 1

define i32 @read_local() {
  %v = load volatile i32, ptr @x
  ret i32 %v
}
