# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=OBJ
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=asm %s -o %t.s
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %t.s -o %t-roundtrip.o
# RUN: llvm-readobj --relocations %t-roundtrip.o | FileCheck %s --check-prefix=ROUNDTRIP

# The explicit suffixes are LLVM's round-trippable spelling for VAX ELF's
# contextual GNU -k GOT/PLT relocations. The displacement specifier remains
# 0xEF in the relocatable object; the linker may set its indirect bit later.
# Addends remain RELA addends on the symbol relocation.

# ENC: movl ext_data@GOT32, %r0{{.*}}encoding: [0xd0,0xef,A,A,A,A,0x50]
# ENC: movl ext_data@GOT32+4, %r1{{.*}}encoding: [0xd0,0xef,A,A,A,A,0x51]
# ENC: calls $0, ext_func@PLT32{{.*}}encoding: [0xfb,0x00,0xef,A,A,A,A]
# ENC: jmp ext_func@PLT32+8{{.*}}encoding: [0x17,0xef,A,A,A,A]
# ENC: movl plain_data, %r2{{.*}}encoding: [0xd0,0xef,A,A,A,A,0x52]
# ENC: movl $plain_data+12, %r3{{.*}}encoding: [0xd0,0x8f,A,A,A,A,0x53]

# OBJ: R_VAX_GOT32 ext_data 0x0
# OBJ-NEXT: R_VAX_GOT32 ext_data 0x4
# OBJ-NEXT: R_VAX_PLT32 ext_func 0x0
# OBJ-NEXT: R_VAX_PLT32 ext_func 0x8
# OBJ-NEXT: R_VAX_PC32 plain_data 0x0
# OBJ-NEXT: R_VAX_32 plain_data 0xC

# ROUNDTRIP: R_VAX_GOT32 ext_data 0x0
# ROUNDTRIP-NEXT: R_VAX_GOT32 ext_data 0x4
# ROUNDTRIP-NEXT: R_VAX_PLT32 ext_func 0x0
# ROUNDTRIP-NEXT: R_VAX_PLT32 ext_func 0x8
# ROUNDTRIP-NEXT: R_VAX_PC32 plain_data 0x0
# ROUNDTRIP-NEXT: R_VAX_32 plain_data 0xC

	.text
	.globl _start
_start:
	movl ext_data@GOT32, %r0
	movl ext_data+4@GOT32, %r1
	calls $0, ext_func@PLT32
	jmp ext_func+8@PLT32
	movl plain_data, %r2
	movl $plain_data+12, %r3
