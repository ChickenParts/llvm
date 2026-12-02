; RUN: llc -mtriple=i386-unknown-none-elf -mcpu=i386 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=x86_64-unknown-none-elf -verify-machineinstrs %s -o - | FileCheck %s

declare i8 @llvm.x86.inb(i16)
declare i16 @llvm.x86.inw(i16)
declare i32 @llvm.x86.inl(i16)
declare void @llvm.x86.outb(i16, i8)
declare void @llvm.x86.outw(i16, i16)
declare void @llvm.x86.outl(i16, i32)

define i8 @read_byte_dx(i16 %port) nounwind {
; CHECK-LABEL: read_byte_dx:
; CHECK: mov{{(zw)?}}l {{.*}}, %edx
; CHECK: inb %dx, %al
; CHECK: ret
  %value = call i8 @llvm.x86.inb(i16 %port)
  ret i8 %value
}

define i16 @read_word_dx(i16 %port) nounwind {
; CHECK-LABEL: read_word_dx:
; CHECK: mov{{(zw)?}}l {{.*}}, %edx
; CHECK: inw %dx, %ax
; CHECK: ret
  %value = call i16 @llvm.x86.inw(i16 %port)
  ret i16 %value
}

define i32 @read_dword_dx(i16 %port) nounwind {
; CHECK-LABEL: read_dword_dx:
; CHECK: mov{{(zw)?}}l {{.*}}, %edx
; CHECK: inl %dx, %eax
; CHECK: ret
  %value = call i32 @llvm.x86.inl(i16 %port)
  ret i32 %value
}

define i8 @read_byte_imm() nounwind {
; CHECK-LABEL: read_byte_imm:
; CHECK-NOT: %dx
; CHECK: inb $42, %al
; CHECK: ret
  %value = call i8 @llvm.x86.inb(i16 42)
  ret i8 %value
}

define void @discard_byte_read(i16 %port) nounwind {
; CHECK-LABEL: discard_byte_read:
; CHECK: mov{{(zw)?}}l {{.*}}, %edx
; CHECK: inb %dx, %al
; CHECK: ret
  %value = call i8 @llvm.x86.inb(i16 %port)
  ret void
}

define i16 @read_word_imm() nounwind {
; CHECK-LABEL: read_word_imm:
; CHECK-NOT: %dx
; CHECK: inw $255, %ax
; CHECK: ret
  %value = call i16 @llvm.x86.inw(i16 255)
  ret i16 %value
}

define i32 @read_dword_imm() nounwind {
; CHECK-LABEL: read_dword_imm:
; CHECK-NOT: %dx
; CHECK: inl $64, %eax
; CHECK: ret
  %value = call i32 @llvm.x86.inl(i16 64)
  ret i32 %value
}

define void @write_byte_dx(i16 %port, i8 %value) nounwind {
; CHECK-LABEL: write_byte_dx:
; CHECK-DAG: mov{{(zw)?}}l {{.*}}, %edx
; CHECK-DAG: mov{{(zb)?}}l {{.*}}, %eax
; CHECK: outb %al, %dx
; CHECK: ret
  call void @llvm.x86.outb(i16 %port, i8 %value)
  ret void
}

define void @write_word_dx(i16 %port, i16 %value) nounwind {
; CHECK-LABEL: write_word_dx:
; CHECK-DAG: mov{{(zw)?}}l {{.*}}, %edx
; CHECK-DAG: mov{{(zw)?}}l {{.*}}, %eax
; CHECK: outw %ax, %dx
; CHECK: ret
  call void @llvm.x86.outw(i16 %port, i16 %value)
  ret void
}

define void @write_dword_dx(i16 %port, i32 %value) nounwind {
; CHECK-LABEL: write_dword_dx:
; CHECK-DAG: mov{{(zw)?}}l {{.*}}, %edx
; CHECK-DAG: movl {{.*}}, %eax
; CHECK: outl %eax, %dx
; CHECK: ret
  call void @llvm.x86.outl(i16 %port, i32 %value)
  ret void
}

define void @write_byte_imm() nounwind {
; CHECK-LABEL: write_byte_imm:
; CHECK-NOT: %dx
; CHECK: movb $32, %al
; CHECK: outb %al, $32
; CHECK: ret
  call void @llvm.x86.outb(i16 32, i8 32)
  ret void
}

define void @write_word_imm() nounwind {
; CHECK-LABEL: write_word_imm:
; CHECK-NOT: %dx
; CHECK: movw $4660, %ax
; CHECK: outw %ax, $33
; CHECK: ret
  call void @llvm.x86.outw(i16 33, i16 4660)
  ret void
}

define void @write_dword_imm() nounwind {
; CHECK-LABEL: write_dword_imm:
; CHECK-NOT: %dx
; CHECK: movl $305419896, %eax
; CHECK: outl %eax, $34
; CHECK: ret
  call void @llvm.x86.outl(i16 34, i32 305419896)
  ret void
}

define void @write_byte_port_256(i8 %value) nounwind {
; CHECK-LABEL: write_byte_port_256:
; CHECK: mov{{(zb)?}}l {{.*}}, %eax
; CHECK: movw $256, %dx
; CHECK: outb %al, %dx
; CHECK: ret
  call void @llvm.x86.outb(i16 256, i8 %value)
  ret void
}

define void @write_ordered_eoi() nounwind {
; CHECK-LABEL: write_ordered_eoi:
; CHECK: movb $32, %al
; CHECK: outb %al, $32
; CHECK: outb %al, $160
; CHECK: ret
  call void @llvm.x86.outb(i16 32, i8 32)
  call void @llvm.x86.outb(i16 160, i8 32)
  ret void
}
