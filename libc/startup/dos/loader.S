// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "startup.h"

// DOS loads the MZ prefix. The protected-mode program is a file overlay
// streamed into DPMI memory through a conventional-memory transfer buffer.
.section .text.dos32.loader,"ax",@progbits
.code16
.globl dos32_mz_header
dos32_mz_header:
  .word 0x5a4d
  .word (overlay - dos32_mz_header) % 512
  .word ((overlay - dos32_mz_header) + 511) / 512
  .word 0                         // relocation count
  .word (load_start - dos32_mz_header) / 16
  .word 1, 1                      // avoid DOS's load-high allocation special case
  .word 0, rm_stack_top - load_start
  .word 0                         // checksum
  .word 0, 0                      // DOS initial IP:CS
  .word 0x40, 0                   // relocation table offset and overlay number
  .zero 64 - (. - dos32_mz_header)

load_start:
  movw 0x2c, %dx                 // real-mode environment segment in the PSP
  movw 0x16, %bx                 // parent PSP segment
  pushw %cs
  popw %es
  cld
  movw $0x80, %si
  movw $(command_tail - load_start), %di
  movw $DOS32_PSP_TAIL_SIZE, %cx
  rep movsb
  pushw %es
  popw %ds
  movw %dx, environment_segment - load_start
  movw %bx, parent_psp - load_start

  movw $0x1687, %ax
  int $0x2f
  testw %ax, %ax
  jnz no_host
  testw $1, %bx
  jz no_host
  movw %di, switch_entry - load_start
  movw %es, switch_entry + 2 - load_start
  movw %si, private_paragraphs - load_start

  callw open_self
  callw seek_overlay
  movw file_handle - load_start, %bx
  movw $(image_header_end - image_header), %cx
  movw $(image_header - load_start), %dx
  movw $0x3f00, %ax
  int $0x21
  jc startup_failed
  cmpw $(image_header_end - image_header), %ax
  jne startup_failed

  cmpl $DOS32_PAYLOAD_MAGIC, image_header - load_start
  jne startup_failed
  cmpl $__dos32_payload_size, image_memory_size - load_start
  jbe startup_failed
  testl $(DOS32_PAGE_SIZE - 1), image_memory_size - load_start
  jnz startup_failed
  cmpl $__dos32_payload_size, image_entry - load_start
  jae startup_failed
  cmpl $(image_header_end - image_header), image_entry - load_start
  jb startup_failed
  callw seek_overlay

  movw %cs, %ax
  addw $((transfer_buffer - load_start) / 16), %ax
  movw %ax, transfer_segment - load_start

  xorw %ax, %ax
  movw private_paragraphs - load_start, %bx
  testw %bx, %bx
  jz enter_dpmi
  movb $0x48, %ah
  int $0x21
  jc startup_failed
enter_dpmi:
  movw %ax, %es
  movw $1, %ax                   // request a 32-bit client
  lcallw *(switch_entry - load_start)
  jc startup_failed
  movw %es:0x2c, %ax               // the DPMI host converted this to a selector
  movw %ax, environment_selector - load_start
  pushw %ds
  popw %es                        // conventional selector for DPMI call records

  movw image_memory_size + 2 - load_start, %bx
  movw image_memory_size - load_start, %cx
  movw $0x0501, %ax
  int $0x31
  jc startup_failed
  movw %cx, image_base - load_start
  movw %bx, image_base + 2 - load_start
  movw %di, image_handle - load_start
  movw %si, image_handle + 2 - load_start

  xorw %ax, %ax
  movw $2, %cx
  int $0x31
  jc startup_failed
  movw %ax, protected_entry + 4 - load_start
  movw $3, %ax
  int $0x31
  jc startup_failed
  addw protected_entry + 4 - load_start, %ax
  movw %ax, data_selector - load_start

  movw protected_entry + 4 - load_start, %bx
  movl $__dos32_stack_top, %edi
  movw $0x409a, %cx               // 32-bit code with read permission
  callw set_descriptor
  movw data_selector - load_start, %bx
  movl image_memory_size - load_start, %edi
  movw $0x4092, %cx               // 32-bit writable data and stack
  callw set_descriptor

  movzwl file_handle - load_start, %eax
  movl %eax, dos_bx - load_start
  movw transfer_segment - load_start, %ax
  movw %ax, dos_ds - load_start

read_overlay:
  movl $__dos32_payload_size, %ecx
  subl bytes_loaded - load_start, %ecx
  jz finish_image
  cmpl $DOS32_TRANSFER_SIZE, %ecx
  jbe read_chunk
  movl $DOS32_TRANSFER_SIZE, %ecx
read_chunk:
  movw %cx, requested_bytes - load_start
  movl %ecx, dos_cx - load_start
  movl $0x3f00, dos_ax - load_start
  movl $0, dos_dx - load_start
  callw simulate_dos
  movw requested_bytes - load_start, %cx
  cmpw %cx, dos_ax - load_start
  jne startup_failed             // the declared overlay must be complete

  pushw %es
  movw data_selector - load_start, %es
  movzwl %cx, %ecx
  movl bytes_loaded - load_start, %edi
  movl $(transfer_buffer - load_start), %esi
  rep movsb (%esi), %es:(%edi)
  movl %edi, bytes_loaded - load_start
  popw %es
  jmp read_overlay

finish_image:
  movl $0x3e00, dos_ax - load_start
  callw simulate_dos

  movw data_selector - load_start, %es
  xorl %eax, %eax
  movl $__dos32_payload_size, %edi
  movl $__dos32_stack_top, %ecx
  subl %edi, %ecx
  rep stosb %al, %es:(%edi)         // clear BSS, heap and stack

  movl image_entry - load_start, %eax
  movl %eax, protected_entry - load_start
  movl $__dos32_stack_top, %edi
  movzwl transfer_segment - load_start, %ebx
  movl $(transfer_buffer - load_start), %ecx
  movl $(startup_info - load_start), %esi
  movw environment_selector - load_start, %gs
  movw data_selector - load_start, %dx
  movw %ds, %ax
  movw %ax, %fs                    // runtime access to the conventional buffer
  movw %dx, %ds
  movw %dx, %ss
  movl %edi, %esp
  ljmpl *%cs:(protected_entry - load_start)

// Open our own ASCIIZ path following the DOS 3+ environment string count.
open_self:
  movw environment_segment - load_start, %ax
  testw %ax, %ax
  jz startup_failed
  decw %ax
  movw %ax, %es
  movb %es:0, %dl                 // preceding DOS memory control block
  cmpb $'M', %dl
  je environment_size
  cmpb $'Z', %dl
  jne startup_failed
environment_size:
  movw %es:3, %cx                 // size in paragraphs
  cmpw $0x1000, %cx
  jb short_environment
  movw $0xffff, %cx
  jmp scan_environment
short_environment:
  shlw $4, %cx
scan_environment:
  incw %ax
  movw %ax, %es
  xorw %di, %di
  xorw %ax, %ax
next_environment_string:
  jcxz startup_failed_near
  repne scasb
  jne startup_failed
  cmpw $4, %cx                    // second NUL, path count, path byte
  jb startup_failed
  cmpb $0, %es:(%di)
  jne next_environment_string
  cmpw $0, %es:1(%di)
  je startup_failed
  addw $3, %di
  subw $3, %cx
  movw %di, %dx
  movw %di, path_offset - load_start
  repne scasb
  jne startup_failed
  movw %di, environment_size_bytes - load_start

  pushw %ds
  pushw %es
  popw %ds
  movw $0x3d00, %ax
  int $0x21
  popw %ds
  jc startup_failed
  movw %ax, file_handle - load_start
  retw
startup_failed_near:
  jmp startup_failed

seek_overlay:
  movw file_handle - load_start, %bx
  movw $((overlay - dos32_mz_header) >> 16), %cx
  movw $((overlay - dos32_mz_header) & 0xffff), %dx
  movw $0x4200, %ax
  int $0x21
  jc startup_failed
  retw

set_descriptor:
  movw %cs, %ax
  andw $3, %ax
  shlw $5, %ax
  orw %ax, %cx
  movw $9, %ax
  int $0x31
  jc startup_failed

  movw image_base + 2 - load_start, %cx
  movw image_base - load_start, %dx
  movw $7, %ax
  int $0x31
  jc startup_failed

  // Service 0008 sets the granularity bit for limits of 1 MB or greater.
  movl %edi, %ecx
  decl %ecx
  movw %cx, %dx
  shrl $16, %ecx
  movw $8, %ax
  int $0x31
  jc startup_failed
  retw

simulate_dos:
  movw $0, dos_flags - load_start
  movl $0, dos_stack - load_start
  movl $(dos_registers - load_start), %edi
  xorw %cx, %cx
  movw $0x21, %bx
  movw $0x0300, %ax
  int $0x31
  jc startup_failed
  testw $1, dos_flags - load_start
  jnz startup_failed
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
protected_entry:
  .long 0
  .word 0
data_selector:
  .word 0
environment_selector:
  .word 0
private_paragraphs:
  .word 0
file_handle:
  .word 0
transfer_segment:
  .word 0
requested_bytes:
  .word 0
bytes_loaded:
  .long 0
image_base:
  .long 0
image_header:
  .long 0
image_entry:
  .long 0
image_memory_size:
  .long 0
image_header_end:

// Keep in sync with StartupInfo in start.cpp.
startup_info:
path_offset:
  .word 0
environment_size_bytes:
  .word 0
environment_segment:
  .word 0
command_tail:
  .zero DOS32_PSP_TAIL_SIZE
image_handle:
  .long 0
parent_psp:
  .word 0

// DPMI 0300h real-mode register image.
dos_registers:
  .long 0, 0, 0, 0               // EDI, ESI, EBP, reserved
dos_bx:
  .long 0
dos_dx:
  .long 0
dos_cx:
  .long 0
dos_ax:
  .long 0
dos_flags:
  .word 0
  .word 0                         // ES
dos_ds:
  .word 0
  .word 0, 0, 0, 0                // FS, GS, IP, CS
dos_stack:
  .word 0, 0                      // SP, SS

  .balign 16
transfer_buffer:
  .zero DOS32_TRANSFER_SIZE
  .zero 1024
rm_stack_top:
  .balign 16
overlay:

.section .dos32.header,"a",@progbits
.long DOS32_PAYLOAD_MAGIC
.long _start
.long __dos32_image_end

.section .note.GNU-stack,"",@progbits
