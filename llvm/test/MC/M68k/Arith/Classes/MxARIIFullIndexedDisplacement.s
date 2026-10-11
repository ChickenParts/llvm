; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --mcpu=M68040 %t.o | FileCheck %s --check-prefix=DIS
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --no-show-raw-insn --mcpu=M68040 - | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' | llvm-mc -triple=m68k -mcpu=M68040 -show-encoding | FileCheck %s --check-prefix=ROUNDTRIP
; RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOC

; Signed-byte displacements retain the brief format. Values outside that
; range use a full-format word displacement when possible.
; ENC: jmp (127,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x10,0x7f]
jmp (127,%a0,%d1.w)
; ENC: jmp (128:w,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x00,0x80]
jmp (128,%a0,%d1.w)
; ENC: jmp (-32768:w,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x80,0x00]
jmp (-32768,%a0,%d1.w)
; ENC: jmp (32768:l,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x30,0x00,0x00,0x80,0x00]
jmp (32768,%a0,%d1.w)
; ENC: jmp (-129:w,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x20,0xff,0x7f]
jmp (-129,%a0,%d1.w)
; ENC: jmp (32767:w,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x7f,0xff]
jmp (32767,%a0,%d1.w)
; ENC: jmp (-32769:l,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x30,0xff,0xff,0x7f,0xff]
jmp (-32769,%a0,%d1.w)
; ENC: jmp (-128,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x10,0x80]
jmp (-128,%a0,%d1.w)
; ENC: jmp (-1,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x10,0xff]
jmp (-1,%a0,%d1.w)

; Explicit widths are preserved, including a full word for a brief-sized value
; and a full long for a word-sized value.
; ENC: jmp (127:w,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x00,0x7f]
jmp (127:w,%a0,%d1.w)
; ENC: jmp (128:l,%a0,%d1*2)
; ENC-SAME: encoding: [0x4e,0xf0,0x1b,0x30,0x00,0x00,0x00,0x80]
jmp (128:l,%a0,%d1.l*2)
; ENC: jmp (128:w,%a0,%d1.W*4)
; ENC-SAME: encoding: [0x4e,0xf0,0x15,0x20,0x00,0x80]
jmp (128,%a0,%d1.w*4)
; ENC: jmp (128:l,%a0,%d1*8)
; ENC-SAME: encoding: [0x4e,0xf0,0x1f,0x30,0x00,0x00,0x00,0x80]
jmp (128:l,%a0,%d1.l*8)

; Full address-register indexed EAs are supported by ordinary memory
; instructions. The source and destination displacement fields follow their
; respective extension words, even when both operands use full format.
; ENC: move.l (128:w,%a0,%d1.W), (32768:l,%a2,%d3*4)
; ENC-SAME: encoding: [0x25,0xb0,0x11,0x20,0x00,0x80,0x3d,0x30,0x00,0x00,0x80,0x00]
move.l (128,%a0,%d1.w), (32768,%a2,%d3.l*4)

; Symbolic fields retain width-specific relocations.
; ENC: jmp (full_long:l,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x30,A,A,A,A]
jmp (full_long,%a0,%d1.w)
; ENC: jmp (full_word:w,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x20,A,A]
jmp (full_word:w,%a0,%d1.w)
nop

; A full extension marker in an unrelated immediate is not an EA, and the
; following instruction remains aligned.
; ENC: move.l #1122304, (4,%a0,%d0)
; ENC-SAME: encoding: [0x21,0xbc,0x00,0x11,0x20,0x00,0x08,0x04]
move.l #0x00112000, (4,%a0,%d0)
nop

; Fixups in two full EAs retain architectural order and field widths.
; ENC: move.l (full_src:l,%a0,%d1.W), (full_dst:w,%a2,%d3*4)
; ENC-SAME: encoding: [0x25,0xb0,0x11,0x30,A,A,A,A,0x3d,0x20,B,B]
move.l (full_src,%a0,%d1.w), (full_dst:w,%a2,%d3.l*4)
nop

; DIS: jmp (127,%a0,%d1.W)
; DIS: jmp (128:w,%a0,%d1.W)
; DIS: jmp (-32768:w,%a0,%d1.W)
; DIS: jmp (32768:l,%a0,%d1.W)
; DIS: jmp (-129:w,%a0,%d1.W)
; DIS: jmp (32767:w,%a0,%d1.W)
; DIS: jmp (-32769:l,%a0,%d1.W)
; DIS: jmp (-128,%a0,%d1.W)
; DIS: jmp (-1,%a0,%d1.W)
; DIS: jmp (127:w,%a0,%d1.W)
; DIS: jmp (128:l,%a0,%d1*2)
; DIS: jmp (128:w,%a0,%d1.W*4)
; DIS: jmp (128:l,%a0,%d1*8)
; DIS: move.l (128:w,%a0,%d1.W), (32768:l,%a2,%d3*4)
; DIS: jmp (0:l,%a0,%d1.W)
; DIS: jmp (0:w,%a0,%d1.W)
; DIS: nop
; DIS: move.l #1122304, (4,%a0,%d0)
; DIS: nop
; DIS: move.l (0:l,%a0,%d1.W), (0:w,%a2,%d3*4)
; DIS: nop

; RELOC: 0x60 R_68K_32 full_long 0x0
; RELOC: 0x68 R_68K_16 full_word 0x0
; RELOC: 0x7A R_68K_32 full_src 0x0
; RELOC: 0x80 R_68K_16 full_dst 0x0

; ROUNDTRIP: jmp (127,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x10,0x7f]
; ROUNDTRIP: jmp (128:w,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x00,0x80]
; ROUNDTRIP: jmp (-32768:w,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x80,0x00]
; ROUNDTRIP: jmp (32768:l,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x30,0x00,0x00,0x80,0x00]
; ROUNDTRIP: jmp (-129:w,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x20,0xff,0x7f]
; ROUNDTRIP: jmp (32767:w,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x20,0x7f,0xff]
; ROUNDTRIP: jmp (-32769:l,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x30,0xff,0xff,0x7f,0xff]
; ROUNDTRIP: jmp (-128,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x10,0x80]
; ROUNDTRIP: jmp (-1,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x10,0xff]
; ROUNDTRIP: move.l (128:w,%a0,%d1.W), (32768:l,%a2,%d3*4)
; ROUNDTRIP-SAME: encoding: [0x25,0xb0,0x11,0x20,0x00,0x80,0x3d,0x30,0x00,0x00,0x80,0x00]
; ROUNDTRIP: move.l (0:l,%a0,%d1.W), (0:w,%a2,%d3*4)
; ROUNDTRIP-SAME: encoding: [0x25,0xb0,0x11,0x30,0x00,0x00,0x00,0x00,0x3d,0x20,0x00,0x00]

; Signed 32-bit endpoints remain full-format and round-trip without narrowing.
; ENC: jmp (-2147483648:l,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x30,0x80,0x00,0x00,0x00]
jmp (-2147483648:l,%a0,%d1.w)
; ENC: jmp (2147483647:l,%a0,%d1.W)
; ENC-SAME: encoding: [0x4e,0xf0,0x11,0x30,0x7f,0xff,0xff,0xff]
jmp (2147483647:l,%a0,%d1.w)
; DIS: jmp (-2147483648:l,%a0,%d1.W)
; DIS: jmp (2147483647:l,%a0,%d1.W)
; ROUNDTRIP: jmp (-2147483648:l,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x30,0x80,0x00,0x00,0x00]
; ROUNDTRIP: jmp (2147483647:l,%a0,%d1.W)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x11,0x30,0x7f,0xff,0xff,0xff]

; The full-format bit must not alter the decoded index register. Cover both
; Dn and An index fields, even and odd registers, and all scale values.
; ENC: jmp (128:w,%a0,%d0)
; ENC-SAME: encoding: [0x4e,0xf0,0x09,0x20,0x00,0x80]
jmp (128,%a0,%d0.l)
; ENC: jmp (128:w,%a0,%d1.W*2)
; ENC-SAME: encoding: [0x4e,0xf0,0x13,0x20,0x00,0x80]
jmp (128,%a0,%d1.w*2)
; ENC: jmp (128:w,%a0,%d6*4)
; ENC-SAME: encoding: [0x4e,0xf0,0x6d,0x20,0x00,0x80]
jmp (128,%a0,%d6.l*4)
; ENC: jmp (128:w,%a0,%d7.W*8)
; ENC-SAME: encoding: [0x4e,0xf0,0x77,0x20,0x00,0x80]
jmp (128,%a0,%d7.w*8)
; ENC: jmp (128:w,%a0,%a0)
; ENC-SAME: encoding: [0x4e,0xf0,0x89,0x20,0x00,0x80]
jmp (128,%a0,%a0.l)
; ENC: jmp (128:w,%a0,%a1.W*2)
; ENC-SAME: encoding: [0x4e,0xf0,0x93,0x20,0x00,0x80]
jmp (128,%a0,%a1.w*2)
; ENC: jmp (128:w,%a0,%a6*4)
; ENC-SAME: encoding: [0x4e,0xf0,0xed,0x20,0x00,0x80]
jmp (128,%a0,%a6.l*4)
; ENC: jmp (128:w,%a0,%sp.W*8)
; ENC-SAME: encoding: [0x4e,0xf0,0xf7,0x20,0x00,0x80]
jmp (128,%a0,%a7.w*8)
; DIS: jmp (128:w,%a0,%d0)
; DIS: jmp (128:w,%a0,%d1.W*2)
; DIS: jmp (128:w,%a0,%d6*4)
; DIS: jmp (128:w,%a0,%d7.W*8)
; DIS: jmp (128:w,%a0,%a0)
; DIS: jmp (128:w,%a0,%a1.W*2)
; DIS: jmp (128:w,%a0,%a6*4)
; DIS: jmp (128:w,%a0,%sp.W*8)
; ROUNDTRIP: jmp (128:w,%a0,%d0)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x09,0x20,0x00,0x80]
; ROUNDTRIP: jmp (128:w,%a0,%d1.W*2)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x13,0x20,0x00,0x80]
; ROUNDTRIP: jmp (128:w,%a0,%d6*4)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x6d,0x20,0x00,0x80]
; ROUNDTRIP: jmp (128:w,%a0,%d7.W*8)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x77,0x20,0x00,0x80]
; ROUNDTRIP: jmp (128:w,%a0,%a0)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x89,0x20,0x00,0x80]
; ROUNDTRIP: jmp (128:w,%a0,%a1.W*2)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0x93,0x20,0x00,0x80]
; ROUNDTRIP: jmp (128:w,%a0,%a6*4)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0xed,0x20,0x00,0x80]
; ROUNDTRIP: jmp (128:w,%a0,%sp.W*8)
; ROUNDTRIP-SAME: encoding: [0x4e,0xf0,0xf7,0x20,0x00,0x80]
