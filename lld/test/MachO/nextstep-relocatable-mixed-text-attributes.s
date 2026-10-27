# REQUIRES: m68k
# Regression for https://github.com/ChickenParts/llvm/issues/261
# RUN: split-file %s %t
# RUN: yaml2obj %t/old-pure.yaml -o %t/old-pure.o
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68040 -filetype=obj %t/current.s -o %t/current.o
# RUN: llvm-readobj --sections %t/old-pure.o | FileCheck %s --check-prefix=INPUT-OLD
# RUN: llvm-readobj --sections %t/current.o | FileCheck %s --check-prefix=INPUT-CURRENT
# RUN: ld64.lld -arch m68k -r %t/old-pure.o -o %t/old-only.o
# RUN: ld64.lld -arch m68k -r %t/current.o -o %t/current-only.o
# RUN: ld64.lld -arch m68k -r %t/old-pure.o %t/current.o -o %t/old-first.o
# RUN: ld64.lld -arch m68k -r %t/current.o %t/old-pure.o -o %t/current-first.o
# RUN: llvm-readobj --sections --section-data --relocations %t/old-first.o | FileCheck %s --check-prefix=OLD-FIRST
# RUN: llvm-readobj --sections --section-data --relocations %t/current-first.o | FileCheck %s --check-prefix=CURRENT-FIRST
# RUN: ld64.lld -arch m68k -r %t/old-first.o -o %t/old-again.o
# RUN: ld64.lld -arch m68k -r %t/current-first.o -o %t/current-again.o
# RUN: llvm-readobj --sections --section-data --relocations %t/old-again.o | FileCheck %s --check-prefix=OLD-FIRST
# RUN: llvm-readobj --sections --section-data --relocations %t/current-again.o | FileCheck %s --check-prefix=CURRENT-FIRST
# RUN: ld64.lld -arch m68k -static -e _start %t/old-again.o -o %t/old-final
# RUN: ld64.lld -arch m68k -static -e _start %t/current-again.o -o %t/current-final
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/old-final | FileCheck %s --check-prefix=FINAL-OLD
# RUN: llvm-objdump --macho --syms --section=__TEXT,__text %t/current-final | FileCheck %s --check-prefix=FINAL-CURRENT
# RUN: yaml2obj %t/data-pure.yaml -o %t/data-pure.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/data-plain.s -o %t/data-plain.o
# RUN: not ld64.lld -arch m68k -r %t/data-pure.o %t/data-plain.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DATA-MISMATCH
# RUN: not ld64.lld -arch m68k -r %t/data-plain.o %t/data-pure.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DATA-MISMATCH
# RUN: sed -e 's/__DATA/__TEXT/g' -e 's/__mixed/__text/g' -e 's/0x80000000/0x02000000/' %t/data-pure.yaml > %t/text-debug.yaml
# RUN: yaml2obj %t/text-debug.yaml -o %t/text-debug.o
# RUN: not ld64.lld -arch m68k -r %t/current.o %t/text-debug.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=DEBUG-MISMATCH

# The first object records instructions as PURE|SOME; the second has no
# instruction attributes. The NeXT output format clears both instruction bits.
# INPUT-OLD: Name: __text
# INPUT-OLD: PureInstructions
# INPUT-OLD: SomeInstructions
# INPUT-CURRENT: Name: __text
# INPUT-CURRENT: Attributes [ (0x0)
# OLD-FIRST: Name: __text
# OLD-FIRST: Type: Regular (0x0)
# OLD-FIRST: Attributes [ (0x2)
# OLD-FIRST-NOT: PureInstructions
# OLD-FIRST-NOT: SomeInstructions
# OLD-FIRST: SectionData (
# OLD-FIRST: 0000: 4E750000 00004E75
# OLD-FIRST: GENERIC_RELOC_VANILLA {{.*}} _pure
# CURRENT-FIRST: Name: __text
# CURRENT-FIRST: Type: Regular (0x0)
# CURRENT-FIRST: Attributes [ (0x2)
# CURRENT-FIRST-NOT: PureInstructions
# CURRENT-FIRST-NOT: SomeInstructions
# CURRENT-FIRST: SectionData (
# CURRENT-FIRST: 0000: 00000000 4E754E75
# CURRENT-FIRST: GENERIC_RELOC_VANILLA {{.*}} _pure
# FINAL-OLD: Contents of (__TEXT,__text) section
# FINAL-OLD: {{[0-9a-f]+}} 4e750000 [[#%x,OLDPURE:]]4e75
# FINAL-OLD: SYMBOL TABLE:
# FINAL-OLD: {{0*}}[[#%x,OLDPURE]] g {{.*}} _pure
# FINAL-CURRENT: Contents of (__TEXT,__text) section
# FINAL-CURRENT: {{[0-9a-f]+}} [[#%x,CURRENTPURE:]] 4e754e75
# FINAL-CURRENT: SYMBOL TABLE:
# FINAL-CURRENT: {{0*}}[[#%x,CURRENTPURE]] g {{.*}} _pure
# DATA-MISMATCH: cannot combine section __DATA,__mixed with inconsistent attributes
# DEBUG-MISMATCH: M68k NeXTSTEP -r only supports S_ATTR_DEBUG in __DWARF

#--- current.s
.text
.globl _start
_start:
.long _pure
rts
#--- data-plain.s
.section __DATA,__mixed,regular
.long 0
#--- old-pure.yaml
--- !mach-o
IsLittleEndian:  false
FileHeader:
  magic:           0xFEEDFACE
  cputype:         0x6
  cpusubtype:      0x1
  filetype:        0x1
  ncmds:           3
  sizeofcmds:      228
  flags:           0x0
LoadCommands:
  - cmd:             LC_SEGMENT
    cmdsize:         124
    segname:         ''
    vmaddr:          0
    vmsize:          2
    fileoff:         256
    filesize:        2
    maxprot:         7
    initprot:        7
    nsects:          1
    flags:           0
    Sections:
      - sectname:        __text
        segname:         __TEXT
        addr:            0x0
        size:            2
        offset:          0x100
        align:           0
        reloff:          0x0
        nreloc:          0
        flags:           0x80000400
        reserved1:       0x0
        reserved2:       0x0
        reserved3:       0x0
        content:         '4E75'
  - cmd:             LC_SYMTAB
    cmdsize:         24
    symoff:          260
    nsyms:           1
    stroff:          272
    strsize:         8
  - cmd:             LC_DYSYMTAB
    cmdsize:         80
    ilocalsym:       0
    nlocalsym:       0
    iextdefsym:      0
    nextdefsym:      1
    iundefsym:       1
    nundefsym:       0
    tocoff:          0
    ntoc:            0
    modtaboff:       0
    nmodtab:         0
    extrefsymoff:    0
    nextrefsyms:     0
    indirectsymoff:  0
    nindirectsyms:   0
    extreloff:       0
    nextrel:         0
    locreloff:       0
    nlocrel:         0
LinkEditData:
  NameList:
    - n_strx:          1
      n_type:          0xF
      n_sect:          1
      n_desc:          0
      n_value:         0
  StringTable:
    - ''
    - _pure
    - ''
...
#--- data-pure.yaml
--- !mach-o
IsLittleEndian: false
FileHeader:
  magic: 0xFEEDFACE
  cputype: 6
  cpusubtype: 2
  filetype: 1
  ncmds: 2
  sizeofcmds: 148
  flags: 0
LoadCommands:
  - cmd: LC_SEGMENT
    cmdsize: 124
    segname: __DATA
    vmaddr: 0
    vmsize: 4
    fileoff: 176
    filesize: 4
    maxprot: 7
    initprot: 3
    nsects: 1
    flags: 0
    Sections:
      - sectname: __mixed
        segname: __DATA
        addr: 0
        size: 4
        offset: 176
        align: 0
        reloff: 0
        nreloc: 0
        flags: 0x80000000
        reserved1: 0
        reserved2: 0
        content: '00000000'
  - cmd: LC_SYMTAB
    cmdsize: 24
    symoff: 180
    nsyms: 0
    stroff: 180
    strsize: 0
...
