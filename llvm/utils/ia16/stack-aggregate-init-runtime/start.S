.code16
.section .start,"ax",@progbits
.globl _start
.type _start,@function
_start:
  cli
  movw $0x4000, %ax
  movw %ax, %ss
  movw $0xf000, %sp
  movw %cs, %ax
  movw %ax, %ds
  movw %ax, %es
  cld
  movw $0xe000, %di
  movw $0xa5a5, %ax
  movw $0x0800, %cx
  rep stosw
  callw test_entry
1:
  hlt
  jmp 1b
.size _start, .-_start
