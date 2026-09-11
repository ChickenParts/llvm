; RUN: split-file %s %t
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -o - %t/fetch-add.ll | FileCheck %s --check-prefix=LIBADD
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -o - %t/fetch-add.ll | FileCheck %s --check-prefix=LIBADD
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -o - %t/fetch-add.ll | FileCheck %s --check-prefix=XADD
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -o - %t/cmpxchg.ll | FileCheck %s --check-prefix=LIBCAS
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -o - %t/cmpxchg.ll | FileCheck %s --check-prefix=LIBCAS
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -o - %t/cmpxchg.ll | FileCheck %s --check-prefix=CMPXCHG
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -o - %t/exchange.ll | FileCheck %s --check-prefix=XCHG
;
; The assembler and final MC encoder share the same historical CPU-floor
; policy. Unsupported operation sets use library calls; native word operations
; remain available on 486 and later CPUs.
;
; LIBADD: callw __atomic_fetch_add_2
; LIBCAS: callw __atomic_compare_exchange_2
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
