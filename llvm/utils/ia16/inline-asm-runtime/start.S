.code16
.text
.globl _start
_start:
  # The boot loader loads code only. Seed the pool and a distinct SS control.
  movw $42, __pool_start
  movw $99, %ss:__pool_start
#ifdef FAR_CODE
  lcallw $0x1000, $direct_pool
#else
  callw direct_pool
#endif
  cmpw $42, %ax
  jne fail
  movw $77, %ax
  pushw %ax
#ifdef FAR_CODE
  lcallw $0x1000, $direct_spill
#else
  callw direct_spill
#endif
  addw $2, %sp
  cmpw $77, %ax
  jne fail
#ifdef FAR_CODE
  lcallw $0x1000, $verify
#else
  callw verify
#endif
  testw %ax, %ax
  jne fail
  movw $0x2000, %ax
  movw %ax, %es
  cmpw $0x135b, %es:0x3000
  jne fail
  cmpw $3, %es:0x3006
  jne fail
  cmpw $0x55aa, 0x3000
  jne fail
  movw %ds, %ax
  cmpw $0x4000, %ax
  jne fail
  movw %ss, %ax
  cmpw $0x3000, %ax
  jne fail
  pushw %cs
  popw %ax
  cmpw $0x1000, %ax
  jne fail
  # Enable A20, then distinguish 0000:0020 from ffff:0030. Casting the
  # latter AS2 offset to a huge pointer wraps to the former physical byte.
  inb $0x92, %al
  orb $2, %al
  andb $0xfe, %al
  outb %al, $0x92
  xorw %ax, %ax
  movw %ax, %es
  movw $0x1111, %es:0x20
  movw $0xffff, %ax
  movw %ax, %es
  movw $0x2222, %es:0x30
  xorw %ax, %ax
  movw %ax, %es
  cmpw $0x1111, %es:0x20
  jne fail
  movw $0xffff, %ax
  movw %ax, %ss
  movw $0x100, %sp
  movw $0x30, %ax
  pushw %ax
#ifdef FAR_CODE
  lcallw $0x1000, $huge_stack_write
#else
  callw huge_stack_write
#endif
  addw $2, %sp
  movw $0x3000, %ax
  movw %ax, %ss
  movw $0x1000, %sp
  xorw %ax, %ax
  movw %ax, %es
  cmpw $0x7bcd, %es:0x20
  jne fail
  movw $0xffff, %ax
  movw %ax, %es
  cmpw $0x2222, %es:0x30
  jne fail
  movb $'P', %al
  outb %al, $0xe9
  movb $0x10, %al
  outb %al, $0xf4
  jmp halt
fail:
  movb $'F', %al
  outb %al, $0xe9
  movb $0x11, %al
  outb %al, $0xf4
halt:
  hlt
  jmp halt
.globl cs_word
cs_word:
  .short 0x9090
