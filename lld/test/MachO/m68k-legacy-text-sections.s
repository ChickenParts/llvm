# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68020 -filetype=obj %t/m68k.s -o %t/m68k.o
# RUN: llvm-readobj --sections %t/m68k.o | FileCheck %s --check-prefix=RAW-SECTION
# RUN: llvm-objdump -d --no-show-raw-insn %t/m68k.o | FileCheck %s --check-prefix=RAW-DIS
# RUN: llvm-objdump --disassemble-symbols=_legacy_code -d --no-show-raw-insn %t/m68k.o | FileCheck %s --check-prefix=RAW-SYMBOL-DIS
# RUN: llvm-objdump -t %t/m68k.o | FileCheck %s --check-prefix=RAW-SYMS
# RUN: yaml2obj %t/debug-text.yaml -o %t/debug-text.o
# RUN: llvm-readobj --sections %t/debug-text.o | FileCheck %s --check-prefix=DEBUG-TEXT-SECTION
# RUN: llvm-objdump -d --no-show-raw-insn %t/debug-text.o | FileCheck %s --check-prefix=DEBUG-TEXT-DIS
# RUN: llvm-objdump -t %t/debug-text.o | FileCheck %s --check-prefix=DEBUG-TEXT-SYMS
# RUN: yaml2obj %t/modern-text.yaml -o %t/modern.o
# RUN: llvm-readobj --sections %t/modern.o | FileCheck %s --check-prefix=MODERN-TEXT-SECTION
# RUN: llvm-objdump -d --no-show-raw-insn %t/modern.o | FileCheck %s --check-prefix=MODERN-DIS
# RUN: llvm-objdump -t %t/modern.o | FileCheck %s --check-prefix=MODERN-SYMS
# RUN: ld64.lld -arch m68k -static -e _legacy_code -o %t/final %t/m68k.o
# RUN: llvm-readobj --sections %t/final | FileCheck %s --check-prefix=FINAL-SECTION
# RUN: llvm-objdump -d --no-show-raw-insn %t/final | FileCheck %s --check-prefix=FINAL-DIS
# RUN: llvm-objdump --disassemble-symbols=_legacy_code -d --no-show-raw-insn %t/final | FileCheck %s --check-prefix=FINAL-SYMBOL-DIS
# RUN: llvm-objdump -t %t/final | FileCheck %s --check-prefix=FINAL-SYMS

# The input and linked output keep the historical S_REGULAR, no-attributes
# section encoding. Data, BSS, debug, and a same-named section in another
# segment must remain non-code.
# RAW-SECTION-LABEL: Name: __text (
# RAW-SECTION-NEXT: Segment: __TEXT (
# RAW-SECTION: Type: Regular (0x0)
# RAW-SECTION-NEXT: Attributes [ (0x0)
# RAW-SECTION-NEXT: ]
# RAW-SECTION-LABEL: Name: __const (
# RAW-SECTION: Segment: __TEXT (
# RAW-SECTION: Type: Regular (0x0)
# RAW-SECTION: Attributes [ (0x0)
# RAW-SECTION-LABEL: Name: __data (
# RAW-SECTION: Segment: __DATA (
# RAW-SECTION: Type: Regular (0x0)
# RAW-SECTION-LABEL: Name: __bss (
# RAW-SECTION: Type: ZeroFill (0x1)
# RAW-SECTION-LABEL: Name: __debug_info (
# RAW-SECTION: Debug (0x20000)
# RAW-SECTION-LABEL: Name: __text (
# RAW-SECTION: Segment: __DATA (

# RAW-DIS-LABEL: Disassembly of section __TEXT,__text:
# RAW-DIS: {{[0-9a-f]+}} <_legacy_code>:
# RAW-DIS: moveq #42, %d0
# RAW-DIS: rts
# RAW-DIS-NOT: _text_constant:
# RAW-DIS-NOT: _wrong_segment_text:

# RAW-SYMBOL-DIS-LABEL: Disassembly of section __TEXT,__text:
# RAW-SYMBOL-DIS: {{[0-9a-f]+}} <_legacy_code>:
# RAW-SYMBOL-DIS: moveq #42, %d0
# RAW-SYMBOL-DIS: rts

# RAW-SYMS-DAG: {{[0-9a-f]+}} l     O __DATA,__bss _bss_symbol
# RAW-SYMS-DAG: {{[0-9a-f]+}} g     O __DATA,__data _data_symbol
# RAW-SYMS-DAG: {{[0-9a-f]+}} g     O __DWARF,__debug_info _debug_symbol
# RAW-SYMS-DAG: {{[0-9a-f]+}} g     F __TEXT,__text _legacy_code
# RAW-SYMS-DAG: {{[0-9a-f]+}} g     O __TEXT,__const _text_constant
# RAW-SYMS-DAG: {{[0-9a-f]+}} g     O __DATA,__text _wrong_segment_text

# The exact section name and segment do not override nonzero attributes.
# DEBUG-TEXT-SECTION: Name: __text (
# DEBUG-TEXT-SECTION-NEXT: Segment: __TEXT (
# DEBUG-TEXT-SECTION: Type: Regular (0x0)
# DEBUG-TEXT-SECTION: Debug (0x20000)
# DEBUG-TEXT-DIS: file format
# DEBUG-TEXT-DIS-NOT: Disassembly of section __TEXT,__text:
# DEBUG-TEXT-SYMS: {{[0-9a-f]+}} g     O __TEXT,__text _debug_text

# A modern flagged M68k section continues to be recognized as code.
# MODERN-TEXT-SECTION: Name: __text (
# MODERN-TEXT-SECTION-NEXT: Segment: __TEXT (
# MODERN-TEXT-SECTION: Type: Regular (0x0)
# MODERN-TEXT-SECTION: PureInstructions (0x800000)
# MODERN-DIS-LABEL: Disassembly of section __TEXT,__text:
# MODERN-DIS: {{[0-9a-f]+}} <_modern_code>:
# MODERN-DIS: moveq #7, %d0
# MODERN-DIS: rts
# MODERN-SYMS: {{[0-9a-f]+}} g     F __TEXT,__text _modern_code

# FINAL-SECTION-LABEL: Name: __text (
# FINAL-SECTION-NEXT: Segment: __TEXT (
# FINAL-SECTION: Type: Regular (0x0)
# FINAL-SECTION-NEXT: Attributes [ (0x0)
# FINAL-SECTION-NEXT: ]

# FINAL-DIS-LABEL: Disassembly of section __TEXT,__text:
# FINAL-DIS: {{[0-9a-f]+}} <_legacy_code>:
# FINAL-DIS: moveq #42, %d0
# FINAL-DIS: rts

# FINAL-SYMBOL-DIS-LABEL: Disassembly of section __TEXT,__text:
# FINAL-SYMBOL-DIS: {{[0-9a-f]+}} <_legacy_code>:
# FINAL-SYMBOL-DIS: moveq #42, %d0
# FINAL-SYMBOL-DIS: rts

# FINAL-SYMS: {{[0-9a-f]+}} g     F __TEXT,__text _legacy_code

#--- m68k.s
.section __TEXT,__text,regular
.globl _legacy_code
_legacy_code:
  moveq #42, %d0
  rts

.section __TEXT,__const,regular
.globl _text_constant
_text_constant:
  .long 0x11223344

.section __DATA,__data,regular
.globl _data_symbol
_data_symbol:
  .long 0x55667788

.zerofill __DATA,__bss,_bss_symbol,4,2

.section __DWARF,__debug_info,regular,debug
.globl _debug_symbol
_debug_symbol:
  .long 0x99aabbcc

.section __DATA,__text,regular
.globl _wrong_segment_text
_wrong_segment_text:
  .long 0xddeeff00

#--- debug-text.yaml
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
    segname: __TEXT
    vmaddr: 0
    vmsize: 4
    fileoff: 176
    filesize: 4
    maxprot: 7
    initprot: 5
    nsects: 1
    flags: 0
    Sections:
      - sectname: __text
        segname: __TEXT
        addr: 0
        size: 4
        offset: 176
        align: 2
        reloff: 0
        nreloc: 0
        flags: 0x02000000
        reserved1: 0
        reserved2: 0
        content: 70004e75
  - cmd: LC_SYMTAB
    cmdsize: 24
    symoff: 180
    nsyms: 1
    stroff: 192
    strsize: 12
LinkEditData:
  NameList:
    - n_strx: 1
      n_type: 0x0f
      n_sect: 1
      n_desc: 0
      n_value: 0
  StringTable: ['', _debug_text]
...

#--- modern-text.yaml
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
    segname: __TEXT
    vmaddr: 0
    vmsize: 4
    fileoff: 176
    filesize: 4
    maxprot: 7
    initprot: 5
    nsects: 1
    flags: 0
    Sections:
      - sectname: __text
        segname: __TEXT
        addr: 0
        size: 4
        offset: 176
        align: 2
        reloff: 0
        nreloc: 0
        flags: 0x80000000
        reserved1: 0
        reserved2: 0
        content: 70074e75
  - cmd: LC_SYMTAB
    cmdsize: 24
    symoff: 180
    nsyms: 1
    stroff: 192
    strsize: 13
LinkEditData:
  NameList:
    - n_strx: 1
      n_type: 0x0f
      n_sect: 1
      n_desc: 0
      n_value: 0
  StringTable: ['', _modern_code]
...
