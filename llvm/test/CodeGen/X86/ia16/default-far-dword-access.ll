; RUN: llc -mtriple=ia16-pc-msdos -target-abi=compact -mcpu=i386 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=compact -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I8086
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=compact -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=compact -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I8086

target triple = "ia16-pc-msdos"

; Compact/large default data pointers are far. A dword access is one native
; operation on 386, with a word-pair fallback on 8086.
define i32 @default_far_load(ptr %p) {
; I386-LABEL: default_far_load:
; I386: movl %es:
; I8086-LABEL: default_far_load:
; I8086-NOT: movl %es:
; I8086-COUNT-2: movw %es:
  %v = load i32, ptr %p, align 4
  %r = add i32 %v, 5
  ret i32 %r
}

define void @default_far_store(ptr %p, i32 %v) {
; I386-LABEL: default_far_store:
; I386: movl {{.*}}, %es:
; I8086-LABEL: default_far_store:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-2: movw {{.*}}, %es:
  store i32 %v, ptr %p, align 4
  ret void
}

define i64 @default_far_i64_load(ptr %p) {
; I386-LABEL: default_far_i64_load:
; I386-COUNT-2: movl %es:
; I8086-LABEL: default_far_i64_load:
; I8086-NOT: movl %es:
; I8086-COUNT-4: movw %es:
  %v = load i64, ptr %p, align 4
  ret i64 %v
}

define void @default_far_i64_store(ptr %p, i64 %v) {
; I386-LABEL: default_far_i64_store:
; I386-COUNT-2: movl {{.*}}, %es:
; I8086-LABEL: default_far_i64_store:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-4: movw {{.*}}, %es:
  store i64 %v, ptr %p, align 4
  ret void
}
