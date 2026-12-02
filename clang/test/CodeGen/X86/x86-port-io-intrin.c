// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -ffreestanding -O2 -I %S/../../../lib/Headers -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -ffreestanding -O2 -I %S/../../../lib/Headers -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -std=c23 -ffreestanding -O2 -I %S/../../../lib/Headers -S -o - %s | FileCheck %s --check-prefix=X64

#include <x86systemintrin.h>

unsigned char read_byte(unsigned short port) { return x86_inb(port); }
unsigned short read_word(unsigned short port) { return x86_inw(port); }
unsigned int read_dword(unsigned short port) { return x86_inl(port); }
void write_byte(unsigned short port, unsigned char value) {
  x86_outb(port, value);
}
void write_word(unsigned short port, unsigned short value) {
  x86_outw(port, value);
}
void write_dword(unsigned short port, unsigned int value) {
  x86_outl(port, value);
}

unsigned char legacy_read_byte(unsigned short port) {
  return __builtin_ia16_inb(port);
}
unsigned short legacy_read_word(unsigned short port) {
  return __builtin_ia16_inw(port);
}
void legacy_write_byte(unsigned short port, unsigned char value) {
  __builtin_ia16_outb(port, value);
}
void legacy_write_word(unsigned short port, unsigned short value) {
  __builtin_ia16_outw(port, value);
}

// IR-LABEL: define{{.*}} i8 @read_byte(i16
// IR: call i8 @llvm.x86.inb(i16
// IR-LABEL: define{{.*}} i16 @read_word(i16
// IR: call i16 @llvm.x86.inw(i16
// IR-LABEL: define{{.*}} i32 @read_dword(i16
// IR: call i32 @llvm.x86.inl(i16
// IR-LABEL: define{{.*}} void @write_byte(i16
// IR: call void @llvm.x86.outb(i16
// IR-LABEL: define{{.*}} void @write_word(i16
// IR: call void @llvm.x86.outw(i16
// IR-LABEL: define{{.*}} void @write_dword(i16
// IR: call void @llvm.x86.outl(i16
// IR-LABEL: define{{.*}} i8 @legacy_read_byte(i16
// IR: call i8 @llvm.x86.inb(i16
// IR-LABEL: define{{.*}} i16 @legacy_read_word(i16
// IR: call i16 @llvm.x86.inw(i16
// IR-LABEL: define{{.*}} void @legacy_write_byte(i16
// IR: call void @llvm.x86.outb(i16
// IR-LABEL: define{{.*}} void @legacy_write_word(i16
// IR: call void @llvm.x86.outw(i16

// ASM-LABEL: read_byte:
// ASM: inb %dx, %al
// ASM-LABEL: read_word:
// ASM: inw %dx, %ax
// ASM-LABEL: read_dword:
// ASM: inl %dx, %eax
// ASM-LABEL: write_byte:
// ASM: outb %al, %dx
// ASM-LABEL: write_word:
// ASM: outw %ax, %dx
// ASM-LABEL: write_dword:
// ASM: outl %eax, %dx
// ASM-LABEL: legacy_read_byte:
// ASM: inb %dx, %al
// ASM-LABEL: legacy_write_word:
// ASM: outw %ax, %dx

// X64-LABEL: read_dword:
// X64: inl %dx, %eax
// X64-LABEL: write_dword:
// X64: outl %eax, %dx
