.code16
.section .start,"ax"
.globl _start
_start:
  cli
  movw $0xff, %ax
  outb %al, $0x21
  outb %al, $0xa1
  movw $0x4000, %ax
  movw %ax, %ss
  movw $ENTRY_SP, %sp
  movw $ENTRY_SP, %bx
  movw $0x55aa, %ss:(%bx)
  movw $0xaa55, %ss:-24(%bx)
  movw $0x1000, %ax
  movw %ax, %es
  movw $0x7654, %es:0xe000
  movw $0x4567, %es:0xf000
  movw $0xabcd, %es:0x8ffe
  movw $0xdcba, %es:0x901c
  movw $0x2000, %ax
  movw %ax, %ds
  movw $0x3000, %ax
  movw %ax, %es
  movw $ENTRY_FLAGS, %ax
  pushw %ax
  popfw
  movw $0x1111, %ax
  movw $0x2222, %bx
  movw $0x3333, %cx
  movw $0x4444, %dx
  movw $0x5555, %si
  movw $0x6666, %di
  movw $0x7777, %bp
  ljmp $0x1000, $raw_entry
