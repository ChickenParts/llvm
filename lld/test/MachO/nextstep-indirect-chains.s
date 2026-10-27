# REQUIRES: m68k
# Regression for https://github.com/ChickenParts/llvm/issues/259
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/a.s -o %t/a.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/b.s -o %t/b.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/provider.s -o %t/provider.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/cycle.s -o %t/cycle.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/duplicate.s -o %t/duplicate.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/strong.s -o %t/strong.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/strong-b.s -o %t/strong-b.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/c.s -o %t/c.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/fixed-b.s -o %t/fixed-b.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/fixed-import.s -o %t/fixed-import.o
# RUN: llvm-ar rcs %t/libaliases.a %t/a.o %t/b.o
# RUN: llvm-ar rcs %t/libprovider.a %t/provider.o
# RUN: llvm-ar rcs %t/libstrong.a %t/strong.o
# RUN: ld64.lld -arch m68k -r %t/main.o %t/a.o %t/b.o -o %t/partial.o
# RUN: llvm-nm -m %t/partial.o | FileCheck %s --check-prefix=CHAIN
# RUN: ld64.lld -arch m68k -r %t/main.o %t/b.o %t/a.o -o %t/reverse.o
# RUN: llvm-nm -m %t/reverse.o | FileCheck %s --check-prefix=CHAIN
# RUN: ld64.lld -arch m68k -r %t/partial.o -o %t/again.o
# RUN: llvm-nm -m %t/again.o | FileCheck %s --check-prefix=CHAIN
# RUN: ld64.lld -arch m68k -r %t/main.o %t/libaliases.a -o %t/archive.o -why_load | FileCheck %s --check-prefix=LOAD
# RUN: llvm-nm -m %t/archive.o | FileCheck %s --check-prefix=CHAIN
# RUN: ld64.lld -arch m68k -r %t/c.o %t/a.o %t/b.o -o %t/three.o
# RUN: llvm-nm -m %t/three.o | FileCheck %s --check-prefix=THREE
# RUN: ld64.lld -arch m68k -r %t/main.o %t/libaliases.a %t/libprovider.a -o %t/archive-provider.o
# RUN: ld64.lld -arch m68k -r %t/main.o %t/libprovider.a %t/libaliases.a -o %t/provider-archive.o
# RUN: llvm-nm -n %t/archive-provider.o | FileCheck %s --check-prefix=FINAL
# RUN: llvm-nm -n %t/provider-archive.o | FileCheck %s --check-prefix=FINAL
# RUN: ld64.lld -arch m68k -r %t/main.o %t/a.o %t/b.o %t/libstrong.a -why_load -o %t/strong-lazy.o > %t/lazy.log
# RUN: not grep -q 'strong.o' %t/lazy.log
# RUN: llvm-nm -m %t/strong-lazy.o | FileCheck %s --check-prefix=CHAIN
# RUN: ld64.lld -arch m68k -static -e _start %t/main.o %t/a.o %t/fixed-b.o %t/libstrong.a %t/fixed-import.o -why_load -o %t/fixed-override | FileCheck %s --check-prefix=FIXED-LOAD
# RUN: llvm-nm -n %t/fixed-override | FileCheck %s --check-prefix=FIXED-SYMS
# RUN: ld64.lld -arch m68k -static -e _start %t/again.o %t/provider.o -o %t/final
# RUN: ld64.lld -arch m68k -static -e _start %t/provider.o %t/main.o %t/a.o %t/b.o -o %t/direct
# RUN: llvm-nm -n %t/final | FileCheck %s --check-prefix=FINAL
# RUN: llvm-nm -n %t/direct | FileCheck %s --check-prefix=FINAL
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/final | FileCheck %s --check-prefix=RELOC
# RUN: not ld64.lld -arch m68k -static -e _start %t/again.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=MISSING
# RUN: not ld64.lld -arch m68k -r %t/a.o %t/cycle.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=CYCLE
# RUN: not ld64.lld -arch m68k -static -e _start %t/main.o %t/a.o %t/cycle.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=CYCLE
# RUN: not ld64.lld -arch m68k -r %t/a.o %t/b.o %t/duplicate.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP
# RUN: not ld64.lld -arch m68k -r %t/a.o %t/b.o %t/strong.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP
# RUN: not ld64.lld -arch m68k -r %t/strong.o %t/a.o %t/b.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP
# RUN: not ld64.lld -arch m68k -r %t/a.o %t/b.o %t/duplicate.o %t/provider.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP
# RUN: not ld64.lld -arch m68k -r %t/a.o %t/b.o %t/strong-b.o %t/provider.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DUP-B

# CHAIN-DAG: (indirect) external _a (for _b)
# CHAIN-DAG: (indirect) external _b (for _missing)
# CHAIN-DAG: (undefined) external _missing
# THREE-DAG: (indirect) external _c (for _a)
# THREE-DAG: (indirect) external _a (for _b)
# THREE-DAG: (indirect) external _b (for _missing)
# LOAD-DAG: _a forced load of {{.*}}(a.o)
# LOAD-DAG: _b forced load of {{.*}}(b.o)
# FIXED-LOAD: _a forced load of {{.*}}(strong.o)
# FIXED-SYMS: {{[0-9a-f]+}} T _a
# FIXED-SYMS-DAG: 05003000 A _b
# FIXED-SYMS-DAG: 05003000 A _fixed_import
# FINAL-DAG: [[#%x,TARGET:]] T _missing
# FINAL-DAG: [[#%x,TARGET]] T _a
# FINAL-DAG: [[#%x,TARGET]] T _b
# RELOC: Contents of (__TEXT,__text) section
# RELOC: {{[0-9a-f]+[ \t]+}}[[#%x,ADDR:]]
# RELOC: SYMBOL TABLE:
# RELOC: {{0*}}[[#%x,ADDR]] g {{.*}} _missing
# MISSING: undefined symbol: _missing
# CYCLE: cycle in indirect symbols
# DUP: duplicate symbol: _a
# DUP-B: duplicate symbol: _b

#--- a.s
.globl _a
.set _a, _b
#--- b.s
.globl _b
.set _b, _missing
#--- main.s
.text
.globl _start
_start:
.long _a
rts
#--- provider.s
.text
.globl _missing
_missing:
rts
#--- cycle.s
.globl _b
.set _b, _a
#--- duplicate.s
.globl _a
.set _a, _missing
#--- strong.s
.text
.globl _a
_a:
rts
#--- strong-b.s
.text
.globl _b
_b:
rts
#--- c.s
.globl _c
.set _c, _a
#--- fixed-b.s
.globl _b
.set _b, _fixed_import
#--- fixed-import.s
.section __TEXT,__fvmlib_init0
.long 0, 0
.globl _fixed_import
_fixed_import = 0x05003000
.globl .file_definition_libsys_s.B.shlib_chain.o
.set .file_definition_libsys_s.B.shlib_chain.o, 0
.globl .shared_library_information_libsys_s.B.shlib
