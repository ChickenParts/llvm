.code16
.text
.globl _start
_start:
  pushw %cs
  popw %ds
  movw $0x3503, %ax
  int $0x21
  movw %bx, oldoff
  movw %es, oldseg
  movw $handler, %dx
  movw $0x2503, %ax
  int $0x21
  callw __compilerrt_abort_impl
  movw oldoff, %dx
  movw oldseg, %ax
  movw %ax, %ds
  movw $0x2503, %ax
  int $0x21
  movw $0x4c47, %ax
  int $0x21
handler:
  pushw %ax
  pushw %ds
  pushw %dx
  pushw %cs
  popw %ds
  incw count
  cmpw $3, count
  je finish
  popw %dx
  popw %ds
  popw %ax
  iretw
finish:
  movw $marker, %dx
  movw $0x0900, %ax
  int $0x21
  movw oldoff, %dx
  movw oldseg, %ax
  movw %ax, %ds
  movw $0x2503, %ax
  int $0x21
  movw $0x4c2a, %ax
  int $0x21
.data
count: .short 0
oldoff: .short 0
oldseg: .short 0
marker: .asciz "ABORT TRAP PASS\r\n$"
