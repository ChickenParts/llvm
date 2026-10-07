# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/start.s -o %t/start.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/defs.s -o %t/defs.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/static %t/start.o %t/defs.o
# RUN: llvm-readobj --file-headers %t/static | FileCheck %s --check-prefix=HEADER
# RUN: llvm-objdump --macho --all-headers %t/static | FileCheck %s --check-prefix=LOAD
# RUN: llvm-nm -n %t/static > %t/symbols
# RUN: llvm-objdump --macho --no-print-imm-hex -d %t/static > %t/disassembly
# RUN: cat %t/symbols %t/disassembly | FileCheck %s --check-prefix=LINK

# HEADER:      MachHeader {
# HEADER:        Magic: Magic (0xFEEDFACE)
# HEADER:        CpuType: MC680x0 (0x6)
# HEADER:        CpuSubType: CPU_SUBTYPE_MC68040 (0x2)
# HEADER:        FileType: Executable (0x2)

# LOAD:      cmd LC_SEGMENT
# LOAD:      segname __PAGEZERO
# LOAD:      vmsize 0x00002000
# LOAD:      cmd LC_SEGMENT
# LOAD:      segname __TEXT
# LOAD:      cmd LC_SYMTAB
# LOAD:      cmd LC_UNIXTHREAD
# LOAD-NOT:  cmd LC_MAIN
# LINK-DAG:  [[#%x, START:]] {{.*}} _start
# LINK-DAG:  [[#%x, CALLEE:]] {{.*}} _callee
# LINK-DAG:  [[#%x, ABS:]] {{.*}} _absolute
# LINK-LABEL: _start:
# LINK:      move.l #[[#%u, ABS + 4]], %d0
# The long branch extension begins at START+8 and must reach CALLEE.
# LINK-NEXT: [[#%x, START + 6]]: 61 ff 00 00 00 10 bsr.l $[[#%x, CALLEE - START - 8]]
# LINK-NEXT: lea (8,%pc), %a0

# RUN: not ld64.lld -arch m68k -static -dylib -o %t/dylib %t/start.o 2>&1 | FileCheck %s --check-prefix=DYNAMIC
# DYNAMIC: error: M68k NeXTSTEP supports only static executable, preload, or relocatable object output

# RUN: not ld64.lld -arch m68k -static -undefined dynamic_lookup -e _start -o %t/dynamic-lookup %t/start.o %t/defs.o 2>&1 | FileCheck %s --check-prefix=UNDEFINED
# UNDEFINED: error: M68k NeXTSTEP does not support non-error undefined symbol treatment

# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/unwind.s -o %t/unwind.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/unwind %t/unwind.o 2>&1 | FileCheck %s --check-prefix=UNWIND
# UNWIND: M68k NeXTSTEP does not support unwind data in __LD,__compact_unwind

# RUN: yaml2obj %t/scattered.yaml -o %t/scattered.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/scattered %t/scattered.o 2>&1 | FileCheck %s --check-prefix=SCATTERED
# SCATTERED: scattered relocations are unsupported for M68k NeXTSTEP

#--- start.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_absolute+4, %d0
  bsr.w _callee
  lea (.Llocal,%pc), %a0
  rts
.Llocal:
  nop

#--- defs.s
.section __TEXT,__text
.globl _callee
_callee:
  rts
.section __DATA,__data
.globl _absolute
_absolute:
  .long 0x12345678

#--- unwind.s
.section __TEXT,__text
.globl _start
_start:
  rts
.section __LD,__compact_unwind
  .long 0, 0, 0, 0

#--- scattered.yaml
--- !mach-o
IsLittleEndian: false
FileHeader:
  magic: 0xFEEDFACE
  cputype: 0x00000006
  cpusubtype: 0x00000002
  filetype: 0x00000001
  ncmds: 1
  sizeofcmds: 124
  flags: 0
LoadCommands:
  - cmd: LC_SEGMENT
    cmdsize: 124
    segname: __TEXT
    vmaddr: 0
    vmsize: 4
    fileoff: 0x98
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
        offset: 0x98
        align: 2
        reloff: 0x9c
        nreloc: 1
        flags: 0x80000000
        reserved1: 0
        reserved2: 0
        content: 00000000
        relocations:
          - address: 0
            symbolnum: 0
            pcrel: false
            length: 2
            extern: false
            type: 0
            scattered: true
            value: 0
