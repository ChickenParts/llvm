; RUN: split-file %s %t
; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -o /dev/null %t/fetch-add.ll 2>&1 | FileCheck %s --check-prefix=ERR486
; RUN: not llc -mtriple=ia16-none-elf -mcpu=80386 -o /dev/null %t/fetch-add.ll 2>&1 | FileCheck %s --check-prefix=ERR486
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -o - %t/fetch-add.ll | FileCheck %s --check-prefix=XADD
; RUN: not llc -mtriple=ia16-none-elf -mcpu=8086 -o /dev/null %t/cmpxchg.ll 2>&1 | FileCheck %s --check-prefix=ERR486
; RUN: not llc -mtriple=ia16-none-elf -mcpu=80386 -o /dev/null %t/cmpxchg.ll 2>&1 | FileCheck %s --check-prefix=ERR486
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -o - %t/cmpxchg.ll | FileCheck %s --check-prefix=CMPXCHG
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -o - %t/exchange.ll | FileCheck %s --check-prefix=XCHG
;
; The assembler and final MC encoder share the same historical CPU-floor
; policy. Exercise the encoder through real IR lowering so selector changes
; cannot silently place 486-only atomic instructions in an 8086/386 object.
;
; ERR486: error: instruction requires: 80486 or later
; XADD: xaddw
; CMPXCHG: cmpxchgw
; CMPXCHG: sete
; XCHG: xchgw

;--- fetch-add.ll
source_filename = "fetch-add.c"
target triple = "ia16-none-elf"

define i16 @fetch_add(ptr %pointer, i16 %value) {
entry:
  %old = atomicrmw add ptr %pointer, i16 %value seq_cst, align 2
  ret i16 %old
}

;--- cmpxchg.ll
source_filename = "cmpxchg.c"
target triple = "ia16-none-elf"

define { i16, i1 } @compare_exchange(ptr %pointer, i16 %expected,
                                     i16 %desired) {
entry:
  %result = cmpxchg ptr %pointer, i16 %expected, i16 %desired
                    seq_cst seq_cst, align 2
  ret { i16, i1 } %result
}

;--- exchange.ll
source_filename = "exchange.c"
target triple = "ia16-none-elf"

define i16 @exchange(ptr %pointer, i16 %value) {
entry:
  %old = atomicrmw xchg ptr %pointer, i16 %value seq_cst, align 2
  ret i16 %old
}
