; RUN: llc -mtriple=ia16-pc-msdos-omf -mcpu=8086 -O0 %s -o - | FileCheck %s --check-prefix=ASM
; RUN: llc -mtriple=ia16-pc-msdos-omf -mcpu=8086 -O0 -filetype=obj %s -o %t.o
; RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC

; The OMF segment fixup names the actual callee, not an ELF symbol! auxiliary.
declare cc 128 void @far_callee()
define void @caller() {
; ASM-LABEL: caller:
; ASM: lcallw $far_callee@SEG16, $far_callee
  call cc 128 void @far_callee()
  ret void
}
; RELOC: Location: 1
; RELOC-NEXT: SelfRelative: No
; RELOC-NEXT: TargetMethod: EXTERNAL
; RELOC-NEXT: Target: far_callee
; RELOC: Location: 2
; RELOC-NEXT: SelfRelative: No
; RELOC-NEXT: TargetMethod: EXTERNAL
; RELOC-NEXT: Target: far_callee
