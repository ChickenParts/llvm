# REQUIRES: x86
# RUN: split-file %s %t
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/def.s -o %t/def.obj
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/ref.s -o %t/ref.obj
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/badref.s -o %t/badref.obj
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/onlyfoo.s -o %t/onlyfoo.obj
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/bareref.s -o %t/bareref.obj
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/baredef.s -o %t/baredef.obj
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/omf_bar_ref.s -o %t/omf_bar_ref.obj
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj %t/elf_bar_def.s -o %t/elf_bar_def.obj
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj %t/elf_baz_ref.s -o %t/elf_baz_ref.obj
# RUN: llvm-mc -triple=ia16-none-omf -mcpu=8086 -filetype=obj %t/omf_baz_def.s -o %t/omf_baz_def.obj
# RUN: ld.lld -m elf_ia16 -Ttext=0x1000 -e _start %t/def.obj %t/ref.obj -o %t/both
# RUN: llvm-nm -n %t/both | FileCheck %s --check-prefix=BOTH
# RUN: llvm-objdump -s -j .data %t/both | FileCheck %s --check-prefix=DATA
# RUN: not ld.lld -m elf_ia16 -Ttext=0x1000 -e bad_start %t/badref.obj %t/onlyfoo.obj -o %t/bad 2>&1 | FileCheck %s --check-prefix=UNDEF
# RUN: ld.lld -m elf_ia16 -Ttext=0x1000 -e bare_start %t/bareref.obj %t/baredef.obj -o %t/bare
# RUN: llvm-nm %t/bare | FileCheck %s --check-prefix=BARE
# RUN: ld.lld -m elf_ia16 -Ttext=0x1000 -e omf_bar_start %t/omf_bar_ref.obj %t/elf_bar_def.obj -o %t/omfbar
# RUN: llvm-nm %t/omfbar | FileCheck %s --check-prefix=OMFELF
# RUN: ld.lld -m elf_ia16 -Ttext=0x1000 -e elf_baz_start %t/elf_baz_ref.obj %t/omf_baz_def.obj -o %t/elfomf
# RUN: llvm-nm %t/elfomf | FileCheck %s --check-prefix=ELFOMF

# BOTH: {{0*}}[[#%x,FOO:]] T foo{{$}}
# BOTH-NEXT: {{0*}}[[#%x,FOO + 2]] T foo_{{$}}
# DATA: {{.*}}00100210
# UNDEF: error: undefined symbol: foo_
# BARE: T foo{{$}}
# OMFELF: T bar_{{$}}
# ELFOMF: T baz_{{$}}

#--- def.s
.text
.globl foo
foo:
  retw
  retw
.globl foo_
foo_:
  retw

#--- ref.s
.text
.globl _start
_start:
  callw foo
  callw foo_
  retw
.data
.globl references
references:
  .short foo
  .short foo_

#--- badref.s
.text
.globl bad_start
bad_start:
  callw foo_
  retw

#--- onlyfoo.s
.text
.globl foo
foo:
  retw

#--- bareref.s
.text
.globl bare_start
bare_start:
  callw foo
  retw

#--- baredef.s
.text
.globl foo
foo:
  retw

#--- omf_bar_ref.s
.text
.globl omf_bar_start
omf_bar_start:
  callw bar_
  retw

#--- elf_bar_def.s
.text
.globl bar_
bar_:
  retw

#--- elf_baz_ref.s
.text
.globl elf_baz_start
elf_baz_start:
  callw baz_
  retw

#--- omf_baz_def.s
.text
.globl baz_
baz_:
  retw
