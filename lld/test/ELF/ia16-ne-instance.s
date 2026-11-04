# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat=ne %t.o -o %t.exe
# RUN: ruby -e 's=File.binread(ARGV[0]); n=s[60,4].unpack1("V"); h=s[n,64]; t=n+h[34,2].unpack1("v"); shift=h[50,2].unpack1("v"); c,d=s[t,16].unpack("v8").each_slice(4).to_a; code=s[c[0]<<shift,4].unpack("v2"); data=s[d[0]<<shift,d[1]]; abort "instance prefix" unless data[0,16]=="\0"*16 && data.getbyte(16)==0x42; abort "bad data offsets #{code}" unless code==[16,18] && d[3]>=20' %t.exe
.section .text,"ax",@progbits
.globl _start
_start:
.word value, zeroed
.section .data,"aw",@progbits
value: .byte 0x42, 0
.section .bss,"aw",@nobits
zeroed: .space 2
