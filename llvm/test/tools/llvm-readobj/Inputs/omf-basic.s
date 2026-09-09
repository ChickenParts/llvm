.section .text,"ax",@progbits
.globl greet
greet:
  movw $msg, %ax
  callw printf
  retw
.section .data,"aw",@progbits
msg:
  .asciz "hello"
