; RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68000 -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o %t.o
; RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOC
; RUN: llvm-objdump -d --mcpu=M68000 %t.o | FileCheck %s --check-prefix=DIS
; RUN: llvm-objdump -d --no-show-raw-insn --mcpu=M68000 %t.o \
; RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
; RUN:   | llvm-mc -triple=m68k -mcpu=M68000 -motorola-integers -show-encoding \
; RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

; Motorola M68000 Family PRM 4-11–4-12: ADDQ supports alterable memory EAs
; with byte, word, or long operands. The address extension is independent of
; the quick field; zero in that field represents the value eight.

; The original NeXT source uses the fused mnemonic and an unqualified absolute
; symbol. These remain absolute-long and preserve addends in the data fixup.
; ENC: addq.l #1, _cnt+0:l
; ENC-SAME: encoding: [0x52,0xb9,A,A,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _cnt+0, kind: FK_Data_4
addq.l #1, _cnt+0
; ENC: addq.l #1, _cnt+4:l
; ENC-SAME: encoding: [0x52,0xb9,A,A,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _cnt+4, kind: FK_Data_4
addql #1,_cnt+4
; ENC: addq.l #1, _cnt+8:l
; ENC-SAME: encoding: [0x52,0xb9,A,A,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _cnt+8, kind: FK_Data_4
addql #1,_cnt+8
; ENC: addq.l #1, _cnt+12:l
; ENC-SAME: encoding: [0x52,0xb9,A,A,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _cnt+12, kind: FK_Data_4
addql #1,_cnt+12

; Absolute-long byte and word records use the same relocatable EA encoding.
; ENC: addq.b #2, _byte_count:l
; ENC-SAME: encoding: [0x54,0x39,A,A,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _byte_count, kind: FK_Data_4
addq.b #2, _byte_count
; ENC: addq.w #3, _word_count:l
; ENC-SAME: encoding: [0x56,0x79,A,A,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _word_count, kind: FK_Data_4
addqw #3,_word_count
; ENC: addq.l #8, _long_count:l
; ENC-SAME: encoding: [0x50,0xb9,A,A,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _long_count, kind: FK_Data_4
addql #8,_long_count

; An explicit short relocation retains the two-byte address extension.
; ENC: addq.l #3, _short_addr:w
; ENC-SAME: encoding: [0x56,0xb8,A,A]
; ENC-NEXT: fixup A - offset: 2, value: _short_addr, kind: FK_Data_2
addq.l #3, _short_addr:w

; Absolute-short destinations accept explicit widths and compact in-range
; constants, independent of the quick arithmetic data size.
; ENC: addq.b #1, $ffff:w
; ENC-SAME: encoding: [0x52,0x38,0xff,0xff]
addq.b #1, 0xffff:w
; ENC: addq.w #2, $1234:w
; ENC-SAME: encoding: [0x54,0x78,0x12,0x34]
addq.w #2, 0x1234
; ENC: addq.l #3, $7fff:w
; ENC-SAME: encoding: [0x56,0xb8,0x7f,0xff]
addq.l #3, 0x7fff

; Large unqualified absolute constants select the 32-bit extension for byte
; and word ADDQ too; the printer retains that choice for disassembly/reassembly.
; ENC: addq.b #1, $12345678:l
; ENC-SAME: encoding: [0x52,0x39,0x12,0x34,0x56,0x78]
addq.b #1, 0x12345678
; ENC: addq.w #2, $12345678:l
; ENC-SAME: encoding: [0x54,0x79,0x12,0x34,0x56,0x78]
addq.w #2, 0x12345678

; Canonical indirect and displacement forms, across all three data sizes.
; ENC: addq.b #8, (%a0)
; ENC-SAME: encoding: [0x50,0x10]
addq.b #8, (%a0)
; ENC: addq.w #2, (4,%sp)
; ENC-SAME: encoding: [0x54,0x6f,0x00,0x04]
addq.w #2, 4(%sp)
; ENC: addq.l #8, (-4,%a3)
; ENC-SAME: encoding: [0x50,0xab,0xff,0xfc]
addq.l #8, -4(%a3)

; Fused Sun spellings and @ addressing select the same instructions.
; ENC: addq.b #8, (%a0)
; ENC-SAME: encoding: [0x50,0x10]
addqb #8,a0@
; ENC: addq.w #2, (4,%sp)
; ENC-SAME: encoding: [0x54,0x6f,0x00,0x04]
addqw #2,sp@(4)

; A numeric absolute-long operand exercises object disassembly and round-trip
; assembly without relying on a linker to resolve the symbol fixups above.
; ENC: addq.l #3, $12345678:l
; ENC-SAME: encoding: [0x56,0xb9,0x12,0x34,0x56,0x78]
addq.l #3, 0x12345678:l

; RELOC-DAG: R_68K_32 _cnt 0x0
; RELOC-DAG: R_68K_32 _cnt 0x4
; RELOC-DAG: R_68K_32 _cnt 0x8
; RELOC-DAG: R_68K_32 _cnt 0xC
; RELOC-DAG: R_68K_32 _byte_count 0x0
; RELOC-DAG: R_68K_32 _word_count 0x0
; RELOC-DAG: R_68K_32 _long_count 0x0
; RELOC-DAG: R_68K_16 _short_addr 0x0

; DIS: addq.b #1, $ffff:w
; DIS: addq.w #2, $1234:w
; DIS: addq.l #3, $7fff:w
; DIS: addq.b #1, $12345678:l
; DIS: addq.w #2, $12345678:l
; DIS: addq.b #8, (%a0)
; DIS: addq.w #2, (4,%sp)
; DIS: addq.l #8, (-4,%a3)
; DIS: addq.l #3, $12345678:l

; ROUNDTRIP: addq.b #1, $ffff:w
; ROUNDTRIP-SAME: encoding: [0x52,0x38,0xff,0xff]
; ROUNDTRIP: addq.l #3, $7fff:w
; ROUNDTRIP-SAME: encoding: [0x56,0xb8,0x7f,0xff]
; ROUNDTRIP: addq.l #3, $12345678:l
