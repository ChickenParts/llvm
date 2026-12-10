# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=vax-unknown-elf -show-inst %s | FileCheck %s --check-prefix=INST
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj --symbols --relocations %t.o | FileCheck %s --check-prefix=OBJ
# RUN: llvm-nm --undefined-only %t.o | FileCheck %s --check-prefix=UNDEF
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DIS

# Register-based addressing must not leave fake registers as undefined ELF
# symbols. Ordinary symbolic expressions retain their relocation and addend.

# ENC: movl 4(%ap), %r0{{.*}}encoding: [0xd0,0xac,0x04,0x50]
# ENC: movl (%ap), %r1{{.*}}encoding: [0xd0,0x6c,0x51]
# ENC: movl (%r2)+, %r3{{.*}}encoding: [0xd0,0x82,0x53]
# ENC: movl 8(%fp), %r4{{.*}}encoding: [0xd0,0xad,0x08,0x54]
# ENC: movl external+4, %r5{{.*}}encoding: [0xd0,0xef,A,A,A,A,0x55]
# ENC: movl 1193046, %r6{{.*}}encoding: [0xd0,0x9f,0x56,0x34,0x12,0x00,0x56]
# ENC: mtpr $scb+2147483648, $17{{.*}}encoding: [0xda,0x8f,A,A,A,A,0x11]

# INST: <MCOperand Expr:4(%ap)>>
# INST: <MCOperand Expr:(%ap)>>
# INST: <MCOperand Expr:(%r2)+>>
# INST: <MCOperand Expr:8(%fp)>>
# INST: <MCOperand Expr:$scb+2147483648>>

# OBJ: Relocations [
# OBJ: R_VAX_PC32 external 0x4
# OBJ: R_VAX_32 scb 0x80000000
# OBJ: Symbols [
# OBJ: Name: function
# OBJ: Name: external
# OBJ: Name: scb

# UNDEF-NOT: U %
# UNDEF: U external
# UNDEF-NEXT: U scb
# UNDEF-NOT: U %

# DIS: movl 4(%ap), %r0
# DIS: movl (%ap), %r1
# DIS: movl (%r2)+, %r3
# DIS: movl 8(%fp), %r4
# DIS: movl 0(%pc), %r5
# DIS: movl 1193046, %r6
# DIS: mtpr $0, $17

	.text
function:
	movl 4(%ap), %r0
	movl (%ap), %r1
	movl (%r2)+, %r3
	movl 8(%fp), %r4
	movl external+4, %r5
	movl 0x123456, %r6
	mtpr $scb+2147483648, $0x11
