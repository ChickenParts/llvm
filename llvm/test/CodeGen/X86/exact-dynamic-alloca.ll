; RUN: split-file %s %t
; RUN: llc -mcpu=i386 -O2 -verify-machineinstrs %t/i386.ll -o - | FileCheck %s --check-prefix=I386
; RUN: llc -mcpu=i386 -target-abi=compact -O2 -verify-machineinstrs %t/ia16.ll -o - | FileCheck %s --check-prefix=IA16

;--- i386.ll
target triple = "i386-unknown-none-elf"

define void @constant() "x86-exact-alloca" {
  %p = call ptr @llvm.x86.alloca.exact(i32 5)
  store volatile i8 1, ptr %p, align 1
  ret void
}

define void @variable(i32 %size) "x86-exact-alloca" {
  %p = call ptr @llvm.x86.alloca.exact(i32 %size)
  store volatile i8 2, ptr %p, align 1
  ret void
}

declare ptr @llvm.x86.alloca.exact(i32)

; I386-LABEL: constant:
; I386: movl %esp, [[STACK:%e[abcd]x]]
; I386-NEXT: leal -5([[STACK]]), %esp
; I386-LABEL: variable:
; I386: subl {{%e[a-z]+}}, [[NEWSP:%e[a-z]+]]
; I386-NEXT: movl [[NEWSP]], %esp

;--- ia16.ll
target triple = "ia16-none-elf"

define void @constant() "x86-exact-alloca" {
  %p = call ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16 5)
  store volatile i8 3, ptr addrspace(2) %p, align 1
  ret void
}

define void @variable(i16 %size) "x86-exact-alloca" {
  %p = call ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16 %size)
  store volatile i8 4, ptr addrspace(2) %p, align 1
  ret void
}

declare ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16)

; IA16-LABEL: constant:
; IA16: {{addw \$-5|subw \$5|leaw -5\(}}
; IA16: movw {{%[a-z]+}}, %sp
; IA16-LABEL: variable:
; IA16: subw {{%[a-z]+}}, [[NEWSP:%[a-z]+]]
; IA16: movw [[NEWSP]], %sp
