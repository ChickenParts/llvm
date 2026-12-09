; RUN: llc -mtriple=i386-unknown-none-elf -mcpu=i386 -O2 -verify-machineinstrs %s -o - | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=i386-unknown-none-elf -mcpu=i386 -Oz -verify-machineinstrs %s -o - | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -target-abi=compact -O2 -verify-machineinstrs %s -o - | FileCheck %s --check-prefix=IA16
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -target-abi=compact -Oz -verify-machineinstrs %s -o - | FileCheck %s --check-prefix=IA16

define void @i386_constant() "x86-exact-alloca" {
  %p = call ptr @llvm.x86.alloca.exact(i32 5)
  store volatile i8 1, ptr %p, align 1
  ret void
}

define void @i386_variable(i32 %size) "x86-exact-alloca" {
  %p = call ptr @llvm.x86.alloca.exact(i32 %size)
  store volatile i8 2, ptr %p, align 1
  ret void
}

define void @ia16_constant() "x86-exact-alloca" {
  %p = call ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16 5)
  store volatile i8 3, ptr addrspace(2) %p, align 1
  ret void
}

define void @ia16_variable(i16 %size) "x86-exact-alloca" {
  %p = call ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16 %size)
  store volatile i8 4, ptr addrspace(2) %p, align 1
  ret void
}

declare ptr @llvm.x86.alloca.exact(i32)
declare ptr addrspace(2) @llvm.x86.ia16.alloca.exact(i16)

; The constant allocation stays dynamic and subtracts five bytes exactly.
; I386-LABEL: i386_constant:
; I386: subl $5, %esp
; I386-NOT: andl $-4, %esp
; I386-LABEL: i386_variable:
; I386: subl {{.*}}, %esp
; I386-NOT: andl $-4, %esp
; IA16-LABEL: ia16_constant:
; IA16: subw $5, %sp
; IA16-NOT: andw $-2, %sp
; IA16-LABEL: ia16_variable:
; IA16: subw {{.*}}, %sp
; IA16-NOT: andw $-2, %sp
