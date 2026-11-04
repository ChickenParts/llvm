// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

.code16
.text
.globl _start
_start:
  xorw %bp, %bp
  pushw %bp
  lcallw $"init_task!"@SEG16, $init_task
  testw %ax, %ax
  jz .Lfailed
  xorw %ax, %ax
  pushw %ax
  lcallw $"wait_event!"@SEG16, $wait_event
  pushw %di
  lcallw $"init_app!"@SEG16, $init_app
  testw %ax, %ax
  jz .Lfailed
  callw probe_main
.Lfailed:
  movw $0x4c01, %ax
  lcallw $"dos3call!"@SEG16, $dos3call
