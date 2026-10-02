; RUN: llc < %s -mtriple=i386-- -mcpu=i386 | FileCheck %s --check-prefix=I386
; RUN: llc < %s -O0 -mtriple=i386-- -mcpu=i386 | FileCheck %s --check-prefix=I386
; RUN: llc < %s -mtriple=i386-- -mcpu=8086 | FileCheck %s --check-prefix=PRE486
; RUN: llc < %s -mtriple=i386-- -mcpu=80186 | FileCheck %s --check-prefix=PRE486
; RUN: llc < %s -mtriple=i386-- -mcpu=80286 | FileCheck %s --check-prefix=PRE486
; RUN: llc < %s -mtriple=i386-- -mcpu=v20 | FileCheck %s --check-prefix=PRE486
; RUN: llc < %s -mtriple=i386-- -mcpu=v30 | FileCheck %s --check-prefix=PRE486
; RUN: llc < %s -mtriple=i386-- -mcpu=i486 | FileCheck %s --check-prefix=I486
; RUN: llc < %s -mtriple=i386-- -mcpu=i586 | FileCheck %s --check-prefix=I586
; RUN: llc < %s -mtriple=i386-- -mcpu=i386 -mattr=+bswap | FileCheck %s --check-prefix=I386-BSWAP
; RUN: llc < %s -mtriple=x86_64-- | FileCheck %s --check-prefix=X64
; RUN: llc < %s -mtriple=x86_64-- -mattr=-bswap | FileCheck %s --check-prefix=X64-NOBSWAP

declare i32 @llvm.bswap.i32(i32)
declare i64 @llvm.bswap.i64(i64)

; PRE486-NOT: bswap
; PRE486: .section

define i32 @swap32(i32 %x) {
; I386-LABEL: swap32:
; I386-NOT: bswap
; I386: retl
; I386-BSWAP-LABEL: swap32:
; I386-BSWAP: bswapl
; I486-LABEL: swap32:
; I486: bswapl
; I586-LABEL: swap32:
; I586: bswapl
; X64-LABEL: swap32:
; X64: bswapl
; X64-NOBSWAP-LABEL: swap32:
; X64-NOBSWAP-NOT: bswap
; X64-NOBSWAP: retq
  %result = call i32 @llvm.bswap.i32(i32 %x)
  ret i32 %result
}

define i64 @swap64(i64 %x) {
; I386-LABEL: swap64:
; I386-NOT: bswap
; I386: retl
; I386-BSWAP-LABEL: swap64:
; I386-BSWAP-COUNT-2: bswapl
; I486-LABEL: swap64:
; I486-COUNT-2: bswapl
; I586-LABEL: swap64:
; I586-COUNT-2: bswapl
; X64-LABEL: swap64:
; X64: bswapq
; X64-NOBSWAP-LABEL: swap64:
; X64-NOBSWAP-NOT: bswap
; X64-NOBSWAP: retq
  %result = call i64 @llvm.bswap.i64(i64 %x)
  ret i64 %result
}
