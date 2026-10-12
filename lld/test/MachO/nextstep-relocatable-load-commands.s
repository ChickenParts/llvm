# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/reloc.s -o %t.input.o
# RUN: ld64.lld -arch m68k -r -o %t.partial.o %t.input.o
# RUN: llvm-readobj --file-headers --sections --relocations --symbols --macho-segment --macho-dysymtab %t.partial.o | FileCheck %s --implicit-check-not='Dysymtab {'
# RUN: llvm-objdump --macho --all-headers %t.partial.o | FileCheck %s --check-prefix=LOAD --implicit-check-not='cmd LC_DYSYMTAB'
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/indirect.s -o %t.indirect.o
# RUN: not ld64.lld -arch m68k -r -o %t.indirect.partial.o %t.indirect.o 2>&1 | FileCheck %s --check-prefix=INDIRECT

# M68k NeXTSTEP partial links retain the ordinary symbol table and external
# relocations, but must omit the unsupported LC_DYSYMTAB command.
# LLD's 32-byte object header padding places the section at 208; its six data
# bytes and one 8-byte relocation put the symbol table at 224.
# CHECK: NumOfLoadCommands: 2
# CHECK: SizeOfLoadCommands: 148
# CHECK: Name: __text (
# CHECK: Offset: 208
# CHECK: RelocationOffset: 0xD8
# CHECK: RelocationCount: 1
# CHECK: Section __text {
# CHECK: 0x0 0 2 1 GENERIC_RELOC_VANILLA 0 _external
# CHECK: Name: _external (
# CHECK: Type: Undef (0x0)
# CHECK: Segment {
# CHECK: Cmd: LC_SEGMENT

# LOAD: MH_MAGIC 6 2 0x00 OBJECT 2 148 0x00000000
# LOAD: cmd LC_SEGMENT
# LOAD: cmd LC_SYMTAB
# LOAD: symoff 224
# LOAD: nsyms 2
# LOAD: stroff 248

# A partial link cannot preserve input indirect-symbol metadata after dropping
# LC_DYSYMTAB, so reject indirect pointer/stub sections rather than emit a
# silently corrupted object.
# INDIRECT: M68k NeXTSTEP -r does not support section __DATA,__nl_symbol_ptr of type 6

#--- reloc.s
.text
.globl _start
.globl _external
_start:
  .long _external
  rts

#--- indirect.s
.section __DATA,__nl_symbol_ptr,non_lazy_symbol_pointers
.indirect_symbol _external
.long 0
