; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 \
; RUN:     -relocation-model=static < %s | FileCheck %s --check-prefix=NEXT-DEFAULT
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 \
; RUN:     -code-model=small -relocation-model=static < %s | FileCheck %s --check-prefix=NEXT-SMALL
; RUN: llc -mtriple=m68k -mcpu=M68040 \
; RUN:     -relocation-model=static < %s | FileCheck %s --check-prefix=GENERIC-DEFAULT

@external_data = external global i32

define i32 @read_external_data() {
; NEXT-DEFAULT-LABEL: read_external_data:
; NEXT-DEFAULT:       move.l _external_data, %d0
; NEXT-SMALL-LABEL:   read_external_data:
; NEXT-SMALL:         move.l (_external_data,%pc), %d0
; GENERIC-DEFAULT-LABEL: read_external_data:
; GENERIC-DEFAULT:    move.l (external_data,%pc), %d0
entry:
  %value = load i32, ptr @external_data, align 4
  ret i32 %value
}
