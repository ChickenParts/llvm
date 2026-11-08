# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/input.s -o %t.o
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/near.s -o %t.near.o
# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %t/segrel.s -o %t.segrel.o
# RUN: ld.lld -m elf_ia16 -T %t/layout.ld %t.o %t.segrel.o -o %t.exe
# RUN: llvm-objdump -s --section=.calls %t.exe | FileCheck %s
# RUN: not ld.lld -m elf_ia16 -T %t/missing.ld %t.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=BAD
# RUN: not ld.lld -m elf_ia16 -T %t/range.ld %t.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not ld.lld -m elf_ia16 --oformat=mz -T %t/layout.ld %t.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=BAD
# RUN: not ld.lld -m elf_ia16 -T %t/layout.ld %t.o %t.near.o -o %t.bad 2>&1 | FileCheck %s --check-prefix=CROSS
# CHECK: 9a1000ff ff9a1200 3412ffff 12009a30
# CHECK-NEXT: {{[0-9a-f]+}} 04002030 04ffffff ff
# BAD: invalid or unsupported fixed IA-16 segment layout for .text
# RANGE: IA-16 offset outside selected segment
# CROSS: near IA-16 relocation crosses code selectors
#--- input.s
.section .text.code,"ax",@progbits
.globl entry
entry:
 nop
.section .text.other,"ax",@progbits
.globl other
other:
 nop
.section .data.probe,"aw",@progbits
.globl data_word
data_word:
 .word 0x3456
.section .calls,"ax",@progbits
lcallw $"entry!"@SEG16, $entry
lcallw $"other!"@SEG16, $other
.word "entry!"@SEG16
.word other
lcallw $"data_word!"@SEG16, $data_word
.word data_word
.word 0
.reloc .-2, R_386_SEGRELATIVE, "entry!"
#--- near.s
.section .calls,"ax",@progbits
callw other
#--- segrel.s
.section .calls,"ax",@progbits
.word 0
.reloc .-2, R_386_SEGRELATIVE, "entry!"
#--- layout.ld
__ia16_selector_.text = 0xffff;
__ia16_offset_origin_.text = 0;
__ia16_selector_.other = 0x1234;
__ia16_offset_origin_.other = 0x500;
__ia16_selector_.data = 0x2000;
__ia16_offset_origin_.data = 0;
SECTIONS {
 .text 0x10 : { *(.text.code) }
 .other 0x512 : { *(.text.other) }
 .data 0x430 : { *(.data.probe) }
 .calls 0x200 : { *(.calls) }
}
#--- missing.ld
__ia16_selector_.text = 0xffff;
SECTIONS {
 .text 0x10 : { *(.text.code) }
 .calls 0x200 : { *(.calls) }
}
#--- range.ld
__ia16_selector_.text = 0xffff;
__ia16_offset_origin_.text = 0x20;
SECTIONS {
 .text 0x10 : { *(.text.code) }
 .calls 0x200 : { *(.calls) }
}
