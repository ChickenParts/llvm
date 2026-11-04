# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat=ne %t.o -o %t.exe
# RUN: ruby -e 's=File.binread(ARGV[0]); n=s[60,4].unpack1("V"); h=s[n,64]; t=n+h[34,2].unpack1("v"); shift=h[50,2].unpack1("v"); code=s[t,2].unpack1("v")<<shift; abort "incorrect data offset" unless s[code,2].unpack1("v")==18' %t.exe
.section .text,"ax",@progbits
.globl _start
_start:
.word object
.section .data,"aw",@progbits
.word 0
object:
.byte 1
