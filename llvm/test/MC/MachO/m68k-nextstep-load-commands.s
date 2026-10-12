# REQUIRES: m68k-registered-target
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/reloc.s -o %t/nextstep.o
# RUN: llvm-readobj --file-headers --sections --relocations --symbols --macho-segment --macho-dysymtab %t/nextstep.o | FileCheck %s --check-prefix=NEXT --implicit-check-not='Dysymtab {'
# RUN: llvm-objdump --macho --all-headers %t/nextstep.o | FileCheck %s --check-prefix=NEXT-LOAD --implicit-check-not='cmd LC_DYSYMTAB'
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/reloc.s -o %t/generic.o
# RUN: llvm-readobj --file-headers --sections --relocations --symbols --macho-segment --macho-dysymtab %t/generic.o | FileCheck %s --check-prefix=GENERIC
# RUN: llvm-objdump --macho --all-headers %t/generic.o | FileCheck %s --check-prefix=GENERIC-LOAD
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/indirect.s -o %t/indirect.o 2>&1 | FileCheck %s --check-prefix=INDIRECT

# The old runtime loader accepts a segment plus LC_SYMTAB, but rejects
# LC_DYSYMTAB. Keep the external nlist and relocation when omitting that
# command. Other Mach-O targets retain the normal load-command set.
# NEXT: NumOfLoadCommands: 2
# NEXT: SizeOfLoadCommands: 148
# NEXT: Name: __text (
# NEXT: Offset: 176
# NEXT: RelocationOffset: 0xB8
# NEXT: RelocationCount: 1
# NEXT: Section __text {
# NEXT: 0x0 0 2 1 GENERIC_RELOC_VANILLA 0 _external
# NEXT: Name: _start (
# NEXT: Extern
# NEXT: Type: Section (0xE)
# NEXT: Name: _external (
# NEXT: Extern
# NEXT: Type: Undef (0x0)
# NEXT: Segment {
# NEXT: Cmd: LC_SEGMENT

# GENERIC: NumOfLoadCommands: 3
# GENERIC: SizeOfLoadCommands: 228
# GENERIC: Dysymtab {

# NEXT-LOAD: MH_MAGIC 6 2 0x00 OBJECT 2 148 0x00000000
# NEXT-LOAD: cmd LC_SEGMENT
# NEXT-LOAD: cmd LC_SYMTAB
# NEXT-LOAD: symoff 192
# GENERIC-LOAD: cmd LC_DYSYMTAB

# INDIRECT: error: M68k NeXTSTEP object files do not support indirect symbols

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
