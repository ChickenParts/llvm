.option norvc
.section .text.boot,"ax"
.global _start
.type _start, @function
_start:
  la sp, __stack_top
  call test_entry
  la t0, exit_block
  li t1, 0x20026
  sd t1, 0(t0)
  sd a0, 8(t0)
  li a0, 0x20
  mv a1, t0
  slli zero, zero, 0x1f
  ebreak
  srai zero, zero, 7
1: j 1b
.size _start, .-_start

.section .data
.align 3
exit_block:
  .dword 0
  .dword 0
