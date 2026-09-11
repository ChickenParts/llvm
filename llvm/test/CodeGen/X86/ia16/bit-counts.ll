; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -verify-machineinstrs -filetype=obj %s -o %t.8086.o
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 -verify-machineinstrs -filetype=obj %s -o %t.186.o
; RUN: llc -mtriple=ia16-none-elf -mcpu=80286 -verify-machineinstrs -filetype=obj %s -o %t.286.o
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -verify-machineinstrs -filetype=obj %s -o %t.386.o
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -verify-machineinstrs -filetype=obj %s -o %t.486.o
; RUN: llc -mtriple=ia16-none-elf -mcpu=pentium -verify-machineinstrs -filetype=obj %s -o %t.pentium.o
;
; All scalar widths must legalize on a word-register target. Object emission
; checks the historical CPU floor as well as instruction selection. Defined
; zero and zero-poison forms exercise distinct generic expansion paths.

declare i8 @llvm.ctlz.i8(i8, i1 immarg)
define i8 @ctlz8(i8 %x) {
  %r = call i8 @llvm.ctlz.i8(i8 %x, i1 false)
  ret i8 %r
}

define i8 @ctlz8_poison(i8 %x) {
  %r = call i8 @llvm.ctlz.i8(i8 %x, i1 true)
  ret i8 %r
}

declare i8 @llvm.cttz.i8(i8, i1 immarg)
define i8 @cttz8(i8 %x) {
  %r = call i8 @llvm.cttz.i8(i8 %x, i1 false)
  ret i8 %r
}

define i8 @cttz8_poison(i8 %x) {
  %r = call i8 @llvm.cttz.i8(i8 %x, i1 true)
  ret i8 %r
}

declare i8 @llvm.ctpop.i8(i8)
define i8 @ctpop8(i8 %x) {
  %r = call i8 @llvm.ctpop.i8(i8 %x)
  ret i8 %r
}

declare i16 @llvm.ctlz.i16(i16, i1 immarg)
define i16 @ctlz16(i16 %x) {
  %r = call i16 @llvm.ctlz.i16(i16 %x, i1 false)
  ret i16 %r
}

define i16 @ctlz16_poison(i16 %x) {
  %r = call i16 @llvm.ctlz.i16(i16 %x, i1 true)
  ret i16 %r
}

declare i16 @llvm.cttz.i16(i16, i1 immarg)
define i16 @cttz16(i16 %x) {
  %r = call i16 @llvm.cttz.i16(i16 %x, i1 false)
  ret i16 %r
}

define i16 @cttz16_poison(i16 %x) {
  %r = call i16 @llvm.cttz.i16(i16 %x, i1 true)
  ret i16 %r
}

declare i16 @llvm.ctpop.i16(i16)
define i16 @ctpop16(i16 %x) {
  %r = call i16 @llvm.ctpop.i16(i16 %x)
  ret i16 %r
}

declare i32 @llvm.ctlz.i32(i32, i1 immarg)
define i32 @ctlz32(i32 %x) {
  %r = call i32 @llvm.ctlz.i32(i32 %x, i1 false)
  ret i32 %r
}

define i32 @ctlz32_poison(i32 %x) {
  %r = call i32 @llvm.ctlz.i32(i32 %x, i1 true)
  ret i32 %r
}

declare i32 @llvm.cttz.i32(i32, i1 immarg)
define i32 @cttz32(i32 %x) {
  %r = call i32 @llvm.cttz.i32(i32 %x, i1 false)
  ret i32 %r
}

define i32 @cttz32_poison(i32 %x) {
  %r = call i32 @llvm.cttz.i32(i32 %x, i1 true)
  ret i32 %r
}

declare i32 @llvm.ctpop.i32(i32)
define i32 @ctpop32(i32 %x) {
  %r = call i32 @llvm.ctpop.i32(i32 %x)
  ret i32 %r
}

declare i64 @llvm.ctlz.i64(i64, i1 immarg)
define i64 @ctlz64(i64 %x) {
  %r = call i64 @llvm.ctlz.i64(i64 %x, i1 false)
  ret i64 %r
}

define i64 @ctlz64_poison(i64 %x) {
  %r = call i64 @llvm.ctlz.i64(i64 %x, i1 true)
  ret i64 %r
}

declare i64 @llvm.cttz.i64(i64, i1 immarg)
define i64 @cttz64(i64 %x) {
  %r = call i64 @llvm.cttz.i64(i64 %x, i1 false)
  ret i64 %r
}

define i64 @cttz64_poison(i64 %x) {
  %r = call i64 @llvm.cttz.i64(i64 %x, i1 true)
  ret i64 %r
}

declare i64 @llvm.ctpop.i64(i64)
define i64 @ctpop64(i64 %x) {
  %r = call i64 @llvm.ctpop.i64(i64 %x)
  ret i64 %r
}
