.section .text.boot,"ax"
.global _start
.type _start, %function
_start:
  ldr x9, =__stack_top
  mov sp, x9
  bl test_entry
  ldr x9, =exit_block
  ldr x10, =0x20026
  str x10, [x9]
  str x0, [x9, #8]
  mov x0, #0x20
  mov x1, x9
  hlt #0xf000
1: b 1b
.size _start, .-_start

.section .data
.align 3
exit_block:
  .quad 0
  .quad 0
