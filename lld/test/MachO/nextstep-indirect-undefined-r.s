# REQUIRES: m68k
# Regression for https://github.com/ChickenParts/llvm/issues/258
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/alias.s -o %t/alias.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/provider.s -o %t/provider.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/conflict.s -o %t/conflict.o
# RUN: llvm-readobj --symbols %t/alias.o | FileCheck %s --check-prefix=INPUT
# RUN: ld64.lld -arch m68k -r %t/main.o %t/alias.o -o %t/partial.o
# RUN: llvm-readobj --symbols --relocations %t/partial.o | FileCheck %s --check-prefix=PARTIAL
# RUN: llvm-nm -m %t/partial.o | FileCheck %s --check-prefix=INDIRECT
# RUN: ld64.lld -arch m68k -r %t/partial.o -o %t/partial-again.o
# RUN: llvm-nm -m %t/partial-again.o | FileCheck %s --check-prefix=INDIRECT
# RUN: ld64.lld -arch m68k -static -e _start %t/partial.o %t/provider.o -o %t/final
# RUN: llvm-nm -n %t/final | FileCheck %s --check-prefix=FINAL
# RUN: not ld64.lld -arch m68k -static -e _start %t/partial.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=MISSING
# RUN: cp %t/alias.o %t/alias2.o
# RUN: not ld64.lld -arch m68k -r %t/alias.o %t/alias2.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP
# RUN: not ld64.lld -arch m68k -r %t/alias.o %t/conflict.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP
# RUN: not ld64.lld -arch m68k -r %t/conflict.o %t/alias.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP
# RUN: not ld64.lld -arch m68k -static -e _start %t/main.o %t/alias.o %t/conflict.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP

# INPUT: Name: _missing
# INPUT: Type: Undef
# INPUT: Name: _public
# INPUT: Type: Indirect
# PARTIAL: _public
# PARTIAL: Name: _public
# PARTIAL: Type: Indirect
# PARTIAL: Name: _missing
# PARTIAL: Type: Undef
# INDIRECT: (indirect) external _public (for _missing)
# FINAL-DAG: {{[0-9a-f]+}} T _missing
# FINAL-DAG: {{[0-9a-f]+}} T _public
# MISSING: undefined symbol: _missing
# DUP: duplicate symbol: _public

#--- alias.s
.globl _public
.set _public, _missing
.data
.long _public
#--- main.s
.text
.globl _start
_start:
.long _public
#--- provider.s
.text
.globl _missing
_missing:
  rts
#--- conflict.s
.text
.globl _public
_public:
  rts
