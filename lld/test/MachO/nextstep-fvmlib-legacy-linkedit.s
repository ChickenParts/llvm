# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/main.s -o %t/main.o
# RUN: yaml2obj %S/Inputs/nextstep-fvmlib-legacy-linkedit.yaml -o %t/legacy.o
# RUN: llvm-ar rcs %t/liblegacy.a %t/legacy.o
# RUN: ld64.lld -arch m68k -static -e _start -o %t/program %t/main.o %t/liblegacy.a
# RUN: llvm-objdump --macho --all-headers %t/program | FileCheck %s --check-prefix=LOAD --implicit-check-not='vmaddr 0x050b0000'
# RUN: sed '/segname: __LINKEDIT/,/  - cmd: LC_LOADFVMLIB/ { s/vmsize: 4/vmsize: 8/; s/filesize: 4/filesize: 8/; }' %S/Inputs/nextstep-fvmlib-legacy-linkedit.yaml > %t/oversized.yaml
# RUN: yaml2obj %t/oversized.yaml -o %t/oversized.o
# RUN: llvm-ar rcs %t/liboversized.a %t/oversized.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/oversized %t/main.o %t/liboversized.a 2>&1 | FileCheck %s --check-prefix=BAD-EXTENT
# RUN: sed '/segname: __LINKEDIT/,/  - cmd: LC_LOADFVMLIB/ s/fileoff: 0/fileoff: 4/' %S/Inputs/nextstep-fvmlib-legacy-linkedit.yaml > %t/nonzero-fileoff.yaml
# RUN: yaml2obj %t/nonzero-fileoff.yaml -o %t/nonzero-fileoff.o
# RUN: llvm-ar rcs %t/libnonzero-fileoff.a %t/nonzero-fileoff.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/nonzero-fileoff %t/main.o %t/libnonzero-fileoff.a 2>&1 | FileCheck %s --check-prefix=BAD-EXTENT
# RUN: yaml2obj %S/Inputs/nextstep-fvmlib-legacy-linkedit-section.yaml -o %t/section.o
# RUN: llvm-ar rcs %t/libsection.a %t/section.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/section %t/main.o %t/libsection.a 2>&1 | FileCheck %s --check-prefix=BAD-SECTION
# RUN: sed 's/vmaddr: 0x050B0000/vmaddr: 0x00002001/' %S/Inputs/nextstep-fvmlib-legacy-linkedit.yaml > %t/rounded-overlap.yaml
# RUN: yaml2obj %t/rounded-overlap.yaml -o %t/rounded-overlap.o
# RUN: llvm-ar rcs %t/librounded-overlap.a %t/rounded-overlap.o
# RUN: not ld64.lld -arch m68k -static -e _start -o %t/rounded-overlap %t/main.o %t/librounded-overlap.a 2>&1 | FileCheck %s --check-prefix=ROUNDED-OVERLAP

# LOAD: cmd LC_LOADFVMLIB
# LOAD-NOT: vmaddr 0x050b0000
# BAD-EXTENT: malformed M68k NeXTSTEP load commands: SG_FVMLIB reservation contains file-backed data
# BAD-SECTION: malformed M68k NeXTSTEP load commands: SG_FVMLIB reservation contains file-backed data
# ROUNDED-OVERLAP: fixed-VM library /usr/lib/libsys_s.shlib reservation [0x2000, 0x4000) overlaps executable segment __TEXT

#--- main.s
.section __TEXT,__text
.globl _start
_start:
  move.l #_archive_symbol, %d0
  rts
