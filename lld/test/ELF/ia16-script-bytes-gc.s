# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/input.s -o %t/ia16.o
# RUN: ld.lld -m elf_ia16 --oformat=binary -T %t/script %t/ia16.o -o %t/no-gc.bin
# RUN: ld.lld -m elf_ia16 --oformat=binary --gc-sections -T %t/script %t/ia16.o -o %t/gc.bin
# RUN: od -An -tx1 %t/no-gc.bin | FileCheck %s --check-prefix=BYTES
# RUN: od -An -tx1 %t/gc.bin | FileCheck %s --check-prefix=BYTES
# RUN: ld.lld -m elf_ia16 --gc-sections -T %t/script %t/ia16.o -o %t/ia16.elf
# RUN: llvm-readobj --sections %t/ia16.elf | FileCheck %s --check-prefix=FLAGS
# RUN: llvm-mc -triple=x86_64-none-elf -filetype=obj %t/input.s -o %t/x64.o
# RUN: ld.lld --oformat=binary --gc-sections -T %t/script %t/x64.o -o %t/x64.bin
# RUN: od -An -tx1 %t/x64.bin | FileCheck %s --check-prefix=BYTES

## GC can discard the allocating SEGELF companions while retaining empty
## .comment!/& and .note.GNU-stack!/& anchors. These must not make subsequent
## script-generated ROM data non-allocating. Explicit INFO data stays omitted.
# BYTES: 55 aa 00 90 c3 00
# BYTES-NOT: 77
# FLAGS: Name: .header
# FLAGS: SHF_ALLOC
# FLAGS: Name: .debug
# FLAGS-NOT: SHF_ALLOC
# FLAGS: AddressAlignment:

#--- input.s
.section .text.rom_entry,"ax",@progbits
.globl rom_entry
rom_entry:
  nop
  ret
.section .comment,"MS",@progbits,1
.asciz "metadata"
.section .note.GNU-stack,"",@progbits

#--- script
ENTRY(rom_entry)
SECTIONS {
  .anchors_bang 0 (NOLOAD) : { *(".*!") }
  .anchors_amp 0 (NOLOAD) : { *(".*&") }
  . = 0;
  .header : { BYTE(0x55) BYTE(0xaa) BYTE(0) }
  .text 3 : SUBALIGN(1) { KEEP(*(.text.rom_entry)) *(.text*) }
  .data : { BYTE(0) }
  .debug 0 (INFO) : { BYTE(0x77) }
  ASSERT(rom_entry == 3, "ROM entry must follow header")
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
