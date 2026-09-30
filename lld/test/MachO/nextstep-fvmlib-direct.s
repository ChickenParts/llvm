# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/no-ref.s -o %t/no-ref.o
# RUN: yaml2obj %t/fvmlib.yaml -o %t/fvmlib
# RUN: ld64.lld -arch m68k -static -e _start -o %t/program %t/main.o %t/fvmlib
# RUN: ruby %S/Inputs/check-nextstep-fvmlib-direct.rb %t/program
# RUN: llvm-objdump --macho --all-headers %t/program | FileCheck %s --check-prefix=LOAD
# RUN: llvm-nm %t/program | FileCheck %s --check-prefix=SYMS
# RUN: llvm-objdump --macho --section-headers %t/program | FileCheck %s --check-prefix=SECTIONS
# RUN: sed -e 's/0x06000000/0x00002000/g' -e 's/0x06000002/0x00002002/' -e 's/0x06000003/0x00002003/' %t/fvmlib.yaml > %t/fvmlib-overlap.yaml
# RUN: yaml2obj %t/fvmlib-overlap.yaml -o %t/fvmlib-overlap
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/overlap %t/main.o %t/fvmlib-overlap 2>&1 | FileCheck %s --check-prefix=OVERLAP
# RUN: sed 's/n_type: 0x0F/n_type: 0x1F/' %t/fvmlib.yaml > %t/fvmlib-private.yaml
# RUN: yaml2obj %t/fvmlib-private.yaml -o %t/fvmlib-private
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/private %t/main.o %t/fvmlib-private 2>&1 | FileCheck %s --check-prefix=PRIVATE
# RUN: sed -e 's/n_type: 0x0F/n_type: 0x01/' -e 's/n_value: 0x06000002/n_value: 0/' %t/fvmlib.yaml > %t/fvmlib-undefined.yaml
# RUN: yaml2obj %t/fvmlib-undefined.yaml -o %t/fvmlib-undefined
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/undefined %t/main.o %t/fvmlib-undefined 2>&1 | FileCheck %s --check-prefix=UNDEFINED
# RUN: sed 's/n_strx: 1$/n_strx: 999/' %t/fvmlib.yaml > %t/fvmlib-bad-strx.yaml
# RUN: yaml2obj %t/fvmlib-bad-strx.yaml -o %t/fvmlib-bad-strx
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/bad-strx %t/main.o %t/fvmlib-bad-strx 2>&1 | FileCheck %s --check-prefix=BAD-STRX
# RUN: sed 's/symoff: 224/symoff: 999999/' %t/fvmlib.yaml > %t/fvmlib-bad-symoff.yaml
# RUN: yaml2obj %t/fvmlib-bad-symoff.yaml -o %t/fvmlib-bad-symoff
# RUN: ruby -e 'File.truncate(ARGV[0], 312)' %t/fvmlib-bad-symoff
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/bad-symoff %t/main.o %t/fvmlib-bad-symoff 2>&1 | FileCheck %s --check-prefix=BAD-SYMOFF
# RUN: sed 's/n_value: 0x06000002/n_value: 0x07000000/' %t/fvmlib.yaml > %t/fvmlib-bad-symaddr.yaml
# RUN: yaml2obj %t/fvmlib-bad-symaddr.yaml -o %t/fvmlib-bad-symaddr
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/bad-symaddr %t/main.o %t/fvmlib-bad-symaddr 2>&1 | FileCheck %s --check-prefix=BAD-SYMADDR
# RUN: sed 's/      name: 20/      name: 44/' %t/fvmlib.yaml > %t/fvmlib-bad-id.yaml
# RUN: yaml2obj %t/fvmlib-bad-id.yaml -o %t/fvmlib-bad-id
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/bad-id %t/main.o %t/fvmlib-bad-id 2>&1 | FileCheck %s --check-prefix=BAD-ID
# RUN: sed 's/cputype: 0x00000006/cputype: 0x00000007/' %t/fvmlib.yaml > %t/fvmlib-bad-cpu.yaml
# RUN: yaml2obj %t/fvmlib-bad-cpu.yaml -o %t/fvmlib-bad-cpu
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/bad-cpu %t/no-ref.o %t/fvmlib-bad-cpu 2>&1 | FileCheck %s --check-prefix=BAD-CPU
# RUN: sed 's/cpusubtype: 0x00000001/cpusubtype: 0x00000063/' %t/fvmlib.yaml > %t/fvmlib-bad-subtype.yaml
# RUN: yaml2obj %t/fvmlib-bad-subtype.yaml -o %t/fvmlib-bad-subtype
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/bad-subtype %t/no-ref.o %t/fvmlib-bad-subtype 2>&1 | FileCheck %s --check-prefix=BAD-SUBTYPE

# LOAD:      cmd LC_LOADFVMLIB
# LOAD-NEXT: cmdsize 44
# LOAD-NOT:  cmd LC_LOADFVMLIB

# SYMS: 06000002 A _runtime_entry
# SYMS-NOT: _private_runtime
# SYMS-NOT: _undefined_runtime

# SECTIONS-NOT: __RUNTIME
# OVERLAP: error: fixed-VM library /usr/lib/libsys_s.shlib reservation [0x2000, 0x6000) overlaps executable segment __TEXT
# PRIVATE: error: undefined symbol: _runtime_entry
# UNDEFINED: error: undefined symbol: _runtime_entry
# BAD-STRX: error: {{.*}}: malformed M68k NeXTSTEP fixed-VM library: symbol name offset is outside the string table
# BAD-SYMOFF: error: {{.*}}: malformed M68k NeXTSTEP fixed-VM library: symbol table extends past end of file
# BAD-SYMADDR: error: {{.*}}: malformed M68k NeXTSTEP fixed-VM library: section symbol address is outside its section
# BAD-ID: error: {{.*}}: malformed M68k NeXTSTEP fixed-VM library: LC_IDFVMLIB name offset is outside its command
# BAD-CPU: error: {{.*}} has architecture {{.*}} which is incompatible with target architecture m68k
# BAD-SUBTYPE: error: {{.*}}: unsupported M68k CPU subtype 99

#--- main.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_runtime_entry, %d0
  rts

#--- no-ref.s
.section __TEXT,__text
.globl _start
_start:
  rts

#--- fvmlib.yaml
--- !mach-o
IsLittleEndian: false
FileHeader:
  magic: 0xFEEDFACE
  cputype: 0x00000006
  cpusubtype: 0x00000001
  filetype: 0x00000003
  ncmds: 3
  sizeofcmds: 192
  flags: 0
LoadCommands:
  - cmd: LC_SEGMENT
    cmdsize: 124
    segname: __RUNTIME
    vmaddr: 0x06000000
    vmsize: 0x2345
    fileoff: 220
    filesize: 4
    maxprot: 5
    initprot: 5
    nsects: 1
    flags: 0
    Sections:
      - sectname: __runtime
        segname: __RUNTIME
        addr: 0x06000000
        size: 4
        offset: 220
        align: 2
        reloff: 0
        nreloc: 0
        flags: 0
        reserved1: 0
        reserved2: 0
        content: DEADBEEF
  - cmd: LC_IDFVMLIB
    cmdsize: 44
    fvmlib:
      name: 20
      minor_version: 55
      header_addr: 0x05000000
    PayloadBytes: [0x2F, 0x75, 0x73, 0x72, 0x2F, 0x6C, 0x69, 0x62, 0x2F, 0x6C, 0x69, 0x62, 0x73, 0x79, 0x73, 0x5F, 0x73, 0x2E, 0x73, 0x68, 0x6C, 0x69, 0x62, 0x00]
  - cmd: LC_SYMTAB
    cmdsize: 24
    symoff: 224
    nsyms: 3
    stroff: 260
    strsize: 52
LinkEditData:
  NameList:
    - n_strx: 1
      n_type: 0x0F
      n_sect: 1
      n_desc: 0
      n_value: 0x06000002
    - n_strx: 16
      n_type: 0x1F
      n_sect: 1
      n_desc: 0
      n_value: 0x06000003
    - n_strx: 33
      n_type: 0x01
      n_sect: 0
      n_desc: 0
      n_value: 0
  StringTable: ['', _runtime_entry, _private_runtime, _undefined_runtime]
...
