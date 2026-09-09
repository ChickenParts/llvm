.code16
.section .start,"ax",@progbits
.globl _start
_start:
  cli
  movw $0x1800, %ax
  movw %ax, %ss
  movw $0xf000, %sp
  movw $0x2000, %ax
  movw %ax, %es
  movw $0xebf4, %es:0x100
  movb $0xfd, %es:0x102
  movw $0x1000, %ax
  movw %ax, %ds
  movw $0x4000, %ax
  movw %ax, %es
  cld
  callw entry
  movb $0x20, %al
  outb %al, $0xf4
  cli
  hlt
