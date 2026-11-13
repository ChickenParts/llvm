; REQUIRES: m68k
; RUN: opt -thinlto-bc -unified-lto %s -o %t.bc
; RUN: ld.lld --lto=full %t.bc -o %t.full
; RUN: llvm-readobj --file-headers %t.full | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --lto=thin %t.bc -o %t.thin
; RUN: llvm-readobj --file-headers %t.thin | FileCheck %s --check-prefix=ELF

; ELF: Class: 32-bit
; ELF: DataEncoding: BigEndian
; ELF: Machine: EM_68K (0x4)

target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @_start() {
  ret void
}
