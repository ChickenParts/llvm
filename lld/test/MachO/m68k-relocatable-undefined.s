# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/start.s -o %t/start.o
# RUN: ld64.lld -arch m68k -r -o %t/partial.o %t/start.o
# RUN: llvm-readobj --relocations --symbols %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/defs.s -o %t/defs.o
# RUN: ld64.lld -arch m68k -static -e _entry -o %t/final %t/partial.o %t/defs.o
# RUN: llvm-readobj --file-headers %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-objdump --macho --disassemble --symbolize-operands %t/final | FileCheck %s --check-prefix=DISASSEMBLY

# PARTIAL: GENERIC_RELOC_VANILLA
# PARTIAL-SAME: _unresolved_api
# PARTIAL: Name: _unresolved_api
# PARTIAL: Type: Undef (0x0)
# FINAL: FileType: Executable (0x2)
# DISASSEMBLY: _entry:
# DISASSEMBLY: bsr.l $6
# DISASSEMBLY: _unresolved_api:
# DISASSEMBLY: rts

#--- start.s
.section __TEXT,__text
.globl _entry
_entry:
  bsr.w _unresolved_api
  rts

#--- defs.s
.section __TEXT,__text
.globl _unresolved_api
_unresolved_api:
  rts
