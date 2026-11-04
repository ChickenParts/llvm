# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat=ne %t.o -o %t.exe
# RUN: ruby -e 's=File.binread(ARGV[0]); n=s[60,4].unpack1("V"); h=s[n,64]; abort "header" unless h[12,2].unpack1("v")==0x302 && h[14,2].unpack1("v")==2 && h[26,2].unpack1("v")==2 && h[28,2].unpack1("v")==2 && h[62,2].unpack1("v")==0x30a; t=n+h[34,2].unpack1("v"); shift=h[50,2].unpack1("v"); c,d=s[t,16].unpack("v8").each_slice(4).to_a; data=s[(d[0]<<shift),d[1]]; a,b,z=s[(c[0]<<shift),6].unpack("v3"); abort "wrong DGROUP offsets" unless data.getbyte(a)==0x41 && data.getbyte(b)==0x42 && z>=d[1] && z+4<=d[3]' %t.exe
.section .text,"ax",@progbits
.globl _start
_start:
.word writable, readonly, zeroed
.section .data,"aw",@progbits
writable: .byte 0x41
.section .rodata,"a",@progbits
readonly: .byte 0x42
.section .bss,"aw",@nobits
zeroed: .space 4
