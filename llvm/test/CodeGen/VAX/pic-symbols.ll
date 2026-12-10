; RUN: llc -mtriple=vax-unknown-chickenos -relocation-model=pic -verify-machineinstrs -filetype=obj < %s -o %t.pic
; RUN: llvm-readobj -r %t.pic | FileCheck %s --check-prefix=PIC
; RUN: llc -mtriple=vax-unknown-chickenos -relocation-model=static -verify-machineinstrs -filetype=obj < %s -o %t.static
; RUN: llvm-readobj -r %t.static | FileCheck %s --check-prefix=STATIC --implicit-check-not=R_VAX_GOT32 --implicit-check-not=R_VAX_PLT32
; RUN: llc -mtriple=vax-unknown-chickenos -relocation-model=pic -verify-machineinstrs < %s | FileCheck %s --check-prefix=ASM

@external_data = external global [8 x i32]
@local_data = dso_local global i32 7
@public_data = global i32 19
declare i32 @external_function()
declare dso_local i32 @local_function()

define ptr @address() {
  ret ptr @external_data
}
; PIC: R_VAX_GOT32 external_data 0x0
; STATIC: R_VAX_PC32 external_data 0x0

define ptr @offset_address() {
  ret ptr getelementptr ([8 x i32], ptr @external_data, i32 0, i32 3)
}
; PIC: R_VAX_GOT32 external_data 0x0
; STATIC: R_VAX_PC32 external_data 0xC
; ASM-LABEL: offset_address:
; ASM: movab external_data@GOT32, [[ADDRESS:%r[0-9]+]]
; ASM-NEXT: movab 12([[ADDRESS]]), %r0

define i32 @offset_load() {
  %value = load i32, ptr getelementptr ([8 x i32], ptr @external_data, i32 0, i32 1)
  ret i32 %value
}
; PIC: R_VAX_GOT32 external_data 0x0
; STATIC: R_VAX_PC32 external_data 0x4
; ASM-LABEL: offset_load:
; ASM: movab external_data@GOT32, [[LOAD:%r[0-9]+]]
; ASM-NEXT: movl 4([[LOAD]]), %r0

define i32 @local_load() {
  %value = load i32, ptr @local_data
  ret i32 %value
}
; PIC: R_VAX_PC32 local_data 0x0
; STATIC: R_VAX_PC32 local_data 0x0

define i32 @public_load() {
  %value = load i32, ptr @public_data
  ret i32 %value
}
; PIC: R_VAX_GOT32 public_data 0x0
; STATIC: R_VAX_PC32 public_data 0x0

define i32 @call_external() {
  %value = call i32 @external_function()
  ret i32 %value
}
; PIC: R_VAX_PLT32 external_function 0x0
; STATIC: R_VAX_PC32 external_function 0x0

define i32 @call_local() {
  %value = call i32 @local_function()
  ret i32 %value
}
; PIC: R_VAX_PC32 local_function 0x0
; STATIC: R_VAX_PC32 local_function 0x0

define void @offset_store(i32 %value) {
  store i32 %value, ptr getelementptr ([8 x i32], ptr @external_data, i32 0, i32 3)
  ret void
}
; PIC: R_VAX_GOT32 external_data 0x0
; STATIC: R_VAX_PC32 external_data 0xC
; ASM-LABEL: offset_store:
; ASM: movab external_data@GOT32, [[STORE:%r[0-9]+]]
; ASM-NEXT: movl {{%r[0-9]+}}, 12([[STORE]])

define ptr @external_function_address() {
  ret ptr @external_function
}
; PIC: R_VAX_GOT32 external_function 0x0
; STATIC: R_VAX_PC32 external_function 0x0

define i32 @indirect_call(ptr %func) {
  %value = call i32 %func()
  ret i32 %value
}
; ASM-LABEL: indirect_call:
; ASM: calls $0, ({{%r[0-9]+}})

define i64 @runtime_helper_call(i64 %a, i64 %b) {
  %value = udiv i64 %a, %b
  ret i64 %value
}
; PIC: R_VAX_PLT32 __udivdi3 0x0
; STATIC: R_VAX_PC32 __udivdi3 0x0
