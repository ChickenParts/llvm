// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

// Minimal MZ loader for an LLVM-linked i386 image at segment offset zero.
// DOS loads the padded payload and both stacks into conventional memory.
.text
.code16
.globl dos32_mz_header
dos32_mz_header:
  .word 0x5a4d
  .word (file_end - dos32_mz_header) % 512
  .word ((file_end - dos32_mz_header) + 511) / 512
  .word 0                       // relocation count
  .word (load_start - dos32_mz_header) / 16
  .word 1, 1                    // avoid DOS loading the image at the top of memory
  .word 0, payload - load_start // DOS initial SS:SP
  .word 0                       // checksum
  .word 0, 0                    // DOS initial IP:CS
  .word 0x40, 0                 // relocation table offset and overlay
  .zero 64 - (. - dos32_mz_header)

load_start:
  pushw %cs
  popw %ds
  movw %cs, %ax
  addw $((payload - load_start) / 16), %ax
  movw %ax, payload_segment - load_start
  movw $0x1687, %ax
  int $0x2f
  testw %ax, %ax
  jnz no_host
  testw $1, %bx
  jz no_host
  movw %di, switch_entry - load_start
  movw %es, switch_entry + 2 - load_start

  // The host may request an additional DOS memory block for its private data.
  xorw %ax, %ax
  testw %si, %si
  jz enter_dpmi
  movw %si, %bx
  movb $0x48, %ah
  int $0x21
  jc startup_failed
enter_dpmi:
  movw %ax, %es
  movw $1, %ax                 // request a 32-bit client
  lcallw *(switch_entry - load_start)
  jc startup_failed

  // Initial CS and DS still use 16-bit descriptors. Allocate a 32-bit
  // code/data pair, sharing the base of the resident ELF payload.
  xorw %ax, %ax
  movw $2, %cx
  int $0x31
  jc startup_failed
  movw %ax, pm_entry + 2 - load_start
  movw $3, %ax
  int $0x31
  jc startup_failed
  addw %cs:(pm_entry + 2 - load_start), %ax
  movw %ax, data_selector - load_start

  movzwl payload_segment - load_start, %esi
  shll $4, %esi
  movw pm_entry + 2 - load_start, %bx
  callw set_base_limit
  movw $0x409a, %cx            // present, executable/readable, 32-bit
  callw set_rights
  movw data_selector - load_start, %bx
  callw set_base_limit
  movw $0x4092, %cx            // present, writable, 32-bit
  callw set_rights

  movw data_selector - load_start, %dx
  movzwl payload_segment - load_start, %ebx
  movw %dx, %ds
  movw %dx, %es
  movw %dx, %ss
  movl $0x10000, %esp
  ljmpw *%cs:(pm_entry - load_start)

set_base_limit:
  movl %esi, %ecx
  shrl $16, %ecx
  movw %si, %dx
  movw $7, %ax
  int $0x31
  jc startup_failed
  xorw %cx, %cx
  movw $0xffff, %dx
  movw $8, %ax
  int $0x31
  jc startup_failed
  retw

set_rights:
  movw %cs, %ax
  andw $3, %ax
  shlw $5, %ax
  orw %ax, %cx
  movw $9, %ax
  int $0x31
  jc startup_failed
  retw

no_host:
  movw $0x4c7d, %ax
  int $0x21
  ud2
startup_failed:
  movw $0x4c7e, %ax
  int $0x21
  ud2

switch_entry:
  .word 0, 0
pm_entry:
  .word 0, 0
data_selector:
  .word 0
payload_segment:
  .word 0
  .zero 1024
  .balign 16
payload:
  .incbin DOS32_PAYLOAD
  .zero 65536 - (. - payload)
file_end:
