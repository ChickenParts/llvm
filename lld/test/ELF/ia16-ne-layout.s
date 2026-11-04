# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat ne %t.o -o %t.exe
# RUN: ruby -e 's = File.binread(ARGV[0]); n = s[60,4].unpack1("V"); h = s[n,64]; tab = n + h[34,2].unpack1("v"); shift = h[50,2].unpack1("v"); segs = s[tab,16].unpack("v8"); abort "bad segment contents" unless s[segs[0] << shift, 1] == "\x90".b && s[(segs[4] << shift) + 16, 1] == "\x42".b' %t.exe

.section .text,"ax",@progbits
.globl _start
_start:
  .byte 0x90
.section .data,"aw",@progbits
  .byte 0x42
