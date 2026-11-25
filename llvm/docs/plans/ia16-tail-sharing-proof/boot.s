.code16
.section .boot,"ax",@progbits
.globl start
start:
  xorw %ax, %ax
  pushw %ax
  movw $boot, %ax
  pushw %ax
  lretw
boot:
  cli
  xorw %ax, %ax
  movw %ax, %ds
  movw %ax, %ss
  movw $0x7000, %sp
  sti
  movw $0x1234, %bp
  movw $0x2345, %bx
  movw $0x3456, %si
  movw $0x4567, %di
  movw $3, %ax
  movw $5, %dx
  callw a
  cmpw $18, %ax
  jne failed
  callw check_frame
  movw $3, %ax
  movw $5, %dx
  callw b
  cmpw $1, %ax
  jne failed
  callw check_frame
  movw $3, %ax
  movw $5, %dx
  callw c
  cmpw $6, %ax
  jne failed
  callw check_frame
  movw $0xf4, %dx
  movw $0x10, %ax
  outw %ax, %dx
  hlt
check_frame:
  cmpw $0x6ffe, %sp
  jne failed
  cmpw $0x1234, %bp
  jne failed
  cmpw $0x2345, %bx
  jne failed
  cmpw $0x3456, %si
  jne failed
  cmpw $0x4567, %di
  jne failed
  retw
failed:
  movw $0xf4, %dx
  movw $0x11, %ax
  outw %ax, %dx
  hlt
.section .text.stub,"ax",@progbits
.globl f
f:
  pushw %bx
  movw %ax, %bx
  movw (%bx), %ax
  addw %dx, %ax
  popw %bx
  retw
