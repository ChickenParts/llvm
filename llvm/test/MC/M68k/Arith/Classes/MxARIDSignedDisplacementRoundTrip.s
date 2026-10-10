; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --no-show-raw-insn --mcpu=M68040 - | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' | llvm-mc -triple=m68k -mcpu=M68040 -show-encoding | FileCheck %s --check-prefix=ROUNDTRIP

; The 16-bit address-register displacement is signed. Its high bit must print
; as a negative value so feeding disassembly back to the assembler preserves
; the compact encoding and effective address.
; ENC: or.l #128, (-32768,%a5)
; ENC-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0x80,0x00]
or.l #128, (-32768,%a5)
; ENC: or.l #128, (32767,%a5)
; ENC-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0x7f,0xff]
or.l #128, (32767,%a5)
; ENC: or.l #128, (-1,%a5)
; ENC-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0xff,0xff]
or.l #128, (-1,%a5)

; The full-width spelling can be normalized back to a compact signed
; displacement on reassembly, as GNU GAS does for the same effective address.
; ENC: or.l #128, (4294967295,%a5)
; ENC-SAME: encoding: [0x00,0xb5,0x00,0x00,0x00,0x80,0x01,0x70,0xff,0xff,0xff,0xff]
or.l #128, (0xffffffff,%a5)

; ROUNDTRIP: or.l #128, (-32768,%a5)
; ROUNDTRIP-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0x80,0x00]
; ROUNDTRIP: or.l #128, (32767,%a5)
; ROUNDTRIP-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0x7f,0xff]
; ROUNDTRIP: or.l #128, (-1,%a5)
; ROUNDTRIP-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0xff,0xff]
; ROUNDTRIP: or.l #128, (-1,%a5)
; ROUNDTRIP-SAME: encoding: [0x00,0xad,0x00,0x00,0x00,0x80,0xff,0xff]
