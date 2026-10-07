# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/start.s -o %t/start.o
# RUN: llvm-mc -triple=x86_64-apple-macosx -filetype=obj %t/x86.s -o %t/x86.o
# RUN: not ld64.lld -arch x86_64 -platform_version macos 10.15 10.15 -r -o %t/wrong-arch %t/x86.o 2>&1 | FileCheck %s --check-prefix=ARCH
# RUN: not ld64.lld -arch m68k -dead_strip -r -o %t/dead-strip %t/start.o 2>&1 | FileCheck %s --check-prefix=DEAD-STRIP
# RUN: test ! -e %t/wrong-arch && test ! -e %t/dead-strip

# ARCH: error: Mach-O -r is currently supported only for static M68k NeXTSTEP output
# DEAD-STRIP: error: M68k NeXTSTEP -r does not support -dead_strip

#--- start.s
.section __TEXT,__text
.globl _start
_start:
  rts

#--- x86.s
.text
.globl _start
_start:
  retq
