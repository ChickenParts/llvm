# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main-single.s -o %t/main-single.o
# RUN: yaml2obj %t/fvmlib.yaml -o %t/fvmlib.o
# RUN: sed 's/_archive_symbol/_archive_symbo2/g' %t/fvmlib.yaml > %t/fvmlib-second.yaml
# RUN: yaml2obj %t/fvmlib-second.yaml -o %t/fvmlib-second.o
# RUN: sed -e 's/_archive_symbol/_unused_symbol/g' -e 's/0x5F, 0x73, 0x2E/0x5F, 0x74, 0x2E/' %t/fvmlib.yaml > %t/fvmlib-unused.yaml
# RUN: yaml2obj %t/fvmlib-unused.yaml -o %t/fvmlib-unused.o
# RUN: sed -e 's/_archive_symbol/_archive_symbo3/g' -e 's/flags: 2/flags: 0/' %t/fvmlib.yaml > %t/fvmlib-empty.yaml
# RUN: yaml2obj %t/fvmlib-empty.yaml -o %t/fvmlib-empty.o
# RUN: llvm-ar rcs %t/libsys_s.a %t/fvmlib.o %t/fvmlib-second.o %t/fvmlib-unused.o %t/fvmlib-empty.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/program %t/main.o %t/libsys_s.a
# RUN: ruby %S/Inputs/check-nextstep-fvmlib.rb %t/program
# RUN: llvm-objdump --macho --all-headers %t/program | FileCheck %s --check-prefix=LOAD
# RUN: llvm-objdump --syms --section=__data --full-contents %t/program | FileCheck %s --check-prefix=DATA
# RUN: sed -e 's/_archive_symbol/_archive_symbo2/g' -e 's/    vmaddr: 0x20000000/    vmaddr: 0x20002000/' %t/fvmlib.yaml > %t/fvmlib-range-complement.yaml
# RUN: yaml2obj %t/fvmlib-range-complement.yaml -o %t/fvmlib-range-complement.o
# RUN: llvm-ar rcs %t/range-complement.a %t/fvmlib.o %t/fvmlib-range-complement.o %t/fvmlib-empty.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/range-complement %t/main.o %t/range-complement.a
# RUN: ruby %S/Inputs/check-nextstep-fvmlib.rb %t/range-complement
# RUN: sed -e 's/_archive_symbol/_archive_symbo2/g' -e 's/    vmaddr: 0x20000000/    vmaddr: 0x00002000/' %t/fvmlib.yaml > %t/fvmlib-range-overlap.yaml
# RUN: yaml2obj %t/fvmlib-range-overlap.yaml -o %t/fvmlib-range-overlap.o
# RUN: llvm-ar rcs %t/range-overlap.a %t/fvmlib.o %t/fvmlib-range-overlap.o %t/fvmlib-empty.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/range-overlap %t/main.o %t/range-overlap.a 2>&1 | FileCheck %s --check-prefix=RANGE-OVERLAP
# RUN: sed -e 's/_archive_symbol/_archive_symbo2/g' -e 's/vmsize: 0x2000/vmsize: 0x4000/' %t/fvmlib.yaml > %t/fvmlib-range-conflict.yaml
# RUN: yaml2obj %t/fvmlib-range-conflict.yaml -o %t/fvmlib-range-conflict.o
# RUN: llvm-ar rcs %t/range-conflict.a %t/fvmlib.o %t/fvmlib-range-conflict.o %t/fvmlib-empty.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/range-conflict %t/main.o %t/range-conflict.a 2>&1 | FileCheck %s --check-prefix=RANGE-CONFLICT
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/no-ref.s -o %t/no-ref.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/no-ref %t/no-ref.o %t/libsys_s.a
# RUN: llvm-objdump --macho --all-headers %t/no-ref | FileCheck %s --check-prefix=NOLOAD
# RUN: llvm-nm %t/no-ref > %t/no-ref.nm
# RUN: not grep _archive_symbol %t/no-ref.nm
# RUN: not grep _archive_symbo2 %t/no-ref.nm
# RUN: not grep _archive_symbo3 %t/no-ref.nm
# RUN: sed -e 's/_archive_symbol/_archive_symbo2/g' -e 's/minor_version: 7/minor_version: 8/' %t/fvmlib.yaml > %t/fvmlib-version-conflict.yaml
# RUN: yaml2obj %t/fvmlib-version-conflict.yaml -o %t/fvmlib-version-conflict.o
# RUN: llvm-ar rcs %t/version-conflict.a %t/fvmlib.o %t/fvmlib-version-conflict.o %t/fvmlib-empty.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/version-conflict %t/main.o %t/version-conflict.a 2>&1 | FileCheck %s --check-prefix=VERSION
# RUN: sed 's/    vmaddr: 0x20000000/    vmaddr: 0x00002000/' %t/fvmlib.yaml > %t/fvmlib-overlap.yaml
# RUN: yaml2obj %t/fvmlib-overlap.yaml -o %t/fvmlib-overlap.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/overlap %t/main-single.o %t/fvmlib-overlap.o 2>&1 | FileCheck %s --check-prefix=OVERLAP
# RUN: sed 's/      name: 20/      name: 16/' %t/fvmlib.yaml > %t/fvmlib-bad-name-offset.yaml
# RUN: yaml2obj %t/fvmlib-bad-name-offset.yaml -o %t/fvmlib-bad-name-offset.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/bad-name-offset %t/main.o %t/fvmlib-bad-name-offset.o 2>&1 | FileCheck %s --check-prefix=BAD-NAME-OFFSET
# RUN: sed 's/0x62, 0x00]/0x62, 0x58]/' %t/fvmlib.yaml > %t/fvmlib-unterminated.yaml
# RUN: yaml2obj %t/fvmlib-unterminated.yaml -o %t/fvmlib-unterminated.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/unterminated %t/main.o %t/fvmlib-unterminated.o 2>&1 | FileCheck %s --check-prefix=UNTERMINATED
# RUN: sed 's/sizeofcmds: 248/sizeofcmds: 244/' %t/fvmlib.yaml > %t/fvmlib-truncated.yaml
# RUN: yaml2obj %t/fvmlib-truncated.yaml -o %t/fvmlib-truncated.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/truncated %t/main.o %t/fvmlib-truncated.o 2>&1 | FileCheck %s --check-prefix=TRUNCATED
# RUN: sed 's/LC_LOADFVMLIB/LC_IDFVMLIB/' %t/fvmlib.yaml > %t/fvmlib-id.yaml
# RUN: yaml2obj %t/fvmlib-id.yaml -o %t/fvmlib-id.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/id-fvmlib %t/main.o %t/fvmlib-id.o 2>&1 | FileCheck %s --check-prefix=ID-FVMLIB
# RUN: sed -e '/  - cmd: LC_LOADFVMLIB/,/  - cmd: LC_SYMTAB/{ /  - cmd: LC_SYMTAB/!d; }' -e 's/ncmds: 4/ncmds: 3/' -e 's/sizeofcmds: 248/sizeofcmds: 204/' %t/fvmlib.yaml > %t/fvmlib-no-load.yaml
# RUN: yaml2obj %t/fvmlib-no-load.yaml -o %t/fvmlib-no-load.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/no-load %t/main.o %t/fvmlib-no-load.o 2>&1 | FileCheck %s --check-prefix=NO-LOAD

# LOAD:      Mach header
# LOAD-NOT:  segname __FIXED_VM
# LOAD:      cmd LC_LOADFVMLIB
# LOAD-NEXT: cmdsize 44
# LOAD-NOT:  cmd LC_LOADFVMLIB
# LOAD-NOT:  segname __FIXED_VM

# DATA: Contents of section __DATA,__data:
# DATA-NEXT: {{0*}}[[#%x, ADDR:]] deadbeef

# NOLOAD:      Mach header
# NOLOAD-NOT:  cmd LC_LOADFVMLIB
# NOLOAD:      cmd LC_UNIXTHREAD
# NOLOAD-NOT:  cmd LC_LOADFVMLIB

# NOLOAD-NOT:  _archive_symbol
# NOLOAD-NOT:  _archive_symbo2

# VERSION: error: conflicting LC_LOADFVMLIB metadata for /usr/lib/libsys_s.shlib
# RANGE-OVERLAP: error: fixed-VM library {{.*}} reservation {{.*}} overlaps executable segment __TEXT
# RANGE-CONFLICT: error: overlapping SG_FVMLIB reservations for /usr/lib/libsys_s.shlib
# OVERLAP: error: fixed-VM library {{.*}} reservation {{.*}} overlaps executable segment __TEXT
# BAD-NAME-OFFSET: error: {{.*}}: malformed M68k NeXTSTEP load commands: LC_LOADFVMLIB name offset is outside its command
# UNTERMINATED: error: {{.*}}: malformed M68k NeXTSTEP load commands: LC_LOADFVMLIB name is not terminated
# TRUNCATED: error: {{.*}}: malformed M68k NeXTSTEP load commands: load command extends past declared command table
# ID-FVMLIB: error: {{.*}}: malformed M68k NeXTSTEP load commands: LC_IDFVMLIB is unsupported for static executable input
# NO-LOAD: error: {{.*}}: malformed M68k NeXTSTEP load commands: SG_FVMLIB segments have no LC_LOADFVMLIB command

#--- main.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_archive_symbol, %d0
  move.l #_archive_symbo2, %d1
  move.l #_archive_symbo3, %d2
  rts

#--- no-ref.s
.section __TEXT,__text
.globl _start
_start:
  rts

#--- main-single.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_archive_symbol, %d0
  rts

#--- fvmlib.yaml
--- !mach-o
IsLittleEndian: false
FileHeader:
  magic: 0xFEEDFACE
  cputype: 0x00000006
  cpusubtype: 0x00000002
  filetype: 0x00000001
  ncmds: 4
  sizeofcmds: 248
  flags: 0
LoadCommands:
  - cmd: LC_SEGMENT
    cmdsize: 56
    segname: __FIXED_VM
    vmaddr: 0x20000000
    vmsize: 0x2000
    fileoff: 0
    filesize: 0
    maxprot: 5
    initprot: 5
    nsects: 0
    flags: 2
  - cmd: LC_SEGMENT
    cmdsize: 124
    segname: __DATA
    vmaddr: 0
    vmsize: 4
    fileoff: 276
    filesize: 4
    maxprot: 3
    initprot: 3
    nsects: 1
    flags: 0
    Sections:
      - sectname: __data
        segname: __DATA
        addr: 0
        size: 4
        offset: 276
        align: 2
        reloff: 0
        nreloc: 0
        flags: 0
        reserved1: 0
        reserved2: 0
        content: DEADBEEF
  - cmd: LC_LOADFVMLIB
    cmdsize: 44
    fvmlib:
      name: 20
      minor_version: 7
      header_addr: 0x20000000
    PayloadBytes: [0x2F, 0x75, 0x73, 0x72, 0x2F, 0x6C, 0x69, 0x62, 0x2F, 0x6C, 0x69, 0x62, 0x73, 0x79, 0x73, 0x5F, 0x73, 0x2E, 0x73, 0x68, 0x6C, 0x69, 0x62, 0x00]
  - cmd: LC_SYMTAB
    cmdsize: 24
    symoff: 280
    nsyms: 1
    stroff: 292
    strsize: 17
LinkEditData:
  NameList:
    - n_strx: 1
      n_type: 0x0F
      n_sect: 1
      n_desc: 0
      n_value: 0
  StringTable: ['', _archive_symbol, '']
...
