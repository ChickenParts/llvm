; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-readobj --relocations - | FileCheck %s --check-prefix=RELOC

; GNU m68k GAS uses a 68020 full-format EA with the index suppressed when an
; address-register displacement does not fit the signed 16-bit form.
; ENC: or.l #128, (33607680,%a5)
; ENC-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x01,0x70,0x02,0x00,0xd0,0x00]
or.l #128, (0x0200d000,%a5)

; Preserve the compact signed 16-bit address-register displacement at both
; endpoints. Values just outside that range use the full-format extension.
; ENC: or.l #128, (-32768,%a5)
; ENC-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0x80,0x00]
or.l #128, (-32768,%a5)
; ENC: or.l #128, (32767,%a5)
; ENC-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0x7f,0xff]
or.l #128, (32767,%a5)
; ENC: or.l #128, (-32769,%a5)
; ENC-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x01,0x70,0xff,0xff,0x7f,0xff]
or.l #128, (-32769,%a5)
; ENC: or.l #128, (32768,%a5)
; ENC-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x01,0x70,0x00,0x00,0x80,0x00]
or.l #128, (32768,%a5)

; Other memory-operation families use the same full EA representation.
; ENC: tst.l (33607680,%a5)
; ENC-SAME: encoding: [0x4a,0xb5,0x01,0x70,0x02,0x00,0xd0,0x00]
tst.l (0x0200d000,%a5)

; The same base-displacement format is available on instruction families whose
; compact displacement records have separate TableGen definitions.
; ENC: subq.l #1, (33607680,%a5)
; ENC-SAME: encoding: [0x53,0xb5,0x01,0x70,0x02,0x00,0xd0,0x00]
subq.l #1, (0x0200d000,%a5)
; ENC: tst.b (33607680,%a5)
; ENC-SAME: encoding: [0x4a,0x35,0x01,0x70,0x02,0x00,0xd0,0x00]
tst.b (0x0200d000,%a5)
; ENC: sne (33607680,%a5)
; ENC-SAME: encoding: [0x56,0xf5,0x01,0x70,0x02,0x00,0xd0,0x00]
sne (0x0200d000,%a5)
; ENC: jmp (33607680,%a5)
; ENC-SAME: encoding: [0x4e,0xf5,0x01,0x70,0x02,0x00,0xd0,0x00]
jmp (0x0200d000,%a5)

; A regular brief indexed EA keeps its previous encoding.
; ENC: or.l #128, (4,%a5,%d0)
; ENC-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x08,0x04]
or.l #128, (4,%a5,%d0)

; Full base displacements are inserted next to their EA extension words, so
; source and destination EAs, and two full EAs, remain in architectural order.
; ENC: move.l (33607680,%a5), (8,%a0)
; ENC-SAME: encoding: [0x21,0x75,0x01,0x70,0x02,0x00,0xd0,0x00,0x00,0x08]
move.l (0x0200d000,%a5), 8(%a0)
; ENC: move.l (8,%a0), (1048576,%a6)
; ENC-SAME: encoding: [0x2d,0xa8,0x00,0x08,0x01,0x70,0x00,0x10,0x00,0x00]
move.l 8(%a0), (0x00100000,%a6)
; ENC: move.l (33607680,%a5), (1048576,%a6)
; ENC-SAME: encoding: [0x2d,0xb5,0x01,0x70,0x02,0x00,0xd0,0x00,0x01,0x70,0x00,0x10,0x00,0x00]
move.l (0x0200d000,%a5), (0x00100000,%a6)

; Relocations for both full EAs point at their respective 32-bit fields.
; ENC: move.l (full_src,%a5), (full_dst,%a6)
; ENC-SAME: encoding: [0x2d,0xb5,0x01,0x70,A,A,A,A,0x01,0x70,B,B,B,B]
move.l (full_src,%a5), (full_dst,%a6)
nop

; 0x0170 in an unrelated immediate is not a full-format marker for the EA.
; The following NOP stays aligned after this compact instruction.
; ENC: move.l #24117248, (4,%a0,%d0)
; ENC-SAME: encoding: [0x21,0xbc,0x01,0x70,0x00,0x00,0x08,0x04]
move.l #0x01700000, (4,%a0,%d0)
nop

; DIS: tst.l (33607680,%a5)
; DIS: subq.l #1, (33607680,%a5)
; DIS: tst.b (33607680,%a5)
; DIS: sne (33607680,%a5)
; DIS: jmp (33607680,%a5)
; DIS: move.l (33607680,%a5), (8,%a0)
; DIS: move.l (8,%a0), (1048576,%a6)
; DIS: move.l (33607680,%a5), (1048576,%a6)
; DIS: move.l (0,%a5), (0,%a6)
; DIS: 94: 4e 71 nop
; DIS: move.l #24117248, (4,%a0,%d0)
; DIS: 9e: 4e 71 nop
; DIS: or.l #128, (-2147483648,%a5)
; DIS: or.l #128, (-1,%a5)

; RELOC: 0x8A R_68K_32 full_src 0x0
; RELOC: 0x90 R_68K_32 full_dst 0x0

; The full displacement accepts all 32 encoded bits, including values whose
; top bit is set.
; ENC: or.l #128, (2147483648,%a5)
; ENC-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x01,0x70,0x80,0x00,0x00,0x00]
or.l #128, (0x80000000,%a5)
; ENC: or.l #128, (4294967295,%a5)
; ENC-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x01,0x70,0xff,0xff,0xff,0xff]
or.l #128, (0xffffffff,%a5)
