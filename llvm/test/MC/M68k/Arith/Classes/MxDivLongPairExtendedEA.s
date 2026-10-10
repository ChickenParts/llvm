; RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-objdump -d --mcpu=M68040 - | FileCheck %s --check-prefix=DIS
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o - | llvm-readobj -r - | FileCheck %s --check-prefix=RELOC

; GNU m68k GAS uses :w/:l on absolute expressions to select the extension
; width explicitly. This avoids the ambiguous MxAS32/MxAL32 parser match.
; ENC: divsl.l $7fff:w, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x78,0x18,0x00,0x7f,0xff]
divsl.l 0x7fff:w, %d0:%d1
; ENC: divs.l $8000:w, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x78,0x1c,0x00,0x80,0x00]
divs.l 0x8000:w, %d0:%d1
; ENC: divul.l $ffffffff:l, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x79,0x10,0x00,0xff,0xff,0xff,0xff]
divul.l 0xffffffff:l, %d0:%d1
; ENC: divu.l ext_abs:l, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x79,0x14,0x00,A,A,A,A]
divu.l ext_abs:l, %d0:%d1

; The legacy PC-relative displacement mode has a signed 16-bit extension.
; A symbolic displacement is explicitly :w so GAS does not choose a 68020
; full-format displacement. The indexed form has a signed 8-bit displacement.
; ENC: divsl.l (8,%pc), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7a,0x18,0x00,0x00,0x08]
divsl.l 8(%pc), %d0:%d1
; ENC: divs.l (ext_pcd,%pc), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7a,0x1c,0x00,A,A]
divs.l ext_pcd:w(%pc), %d0:%d1
; ENC: divul.l (8,%pc), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7a,0x10,0x00,0x00,0x08]
divul.l 8(%pc), %d0:%d1
; ENC: divu.l (ext_pcu,%pc), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7a,0x14,0x00,A,A]
divu.l ext_pcu:w(%pc), %d0:%d1

; PC-indexed brief forms retain the index register's .W/.L selection.
; ENC: divsl.l (4,%pc,%d2.W), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7b,0x18,0x00,0x20,0x04]
divsl.l (4,%pc,%d2.w), %d0:%d1
; ENC: divs.l (ext_pci,%pc,%d2.W), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7b,0x1c,0x00,0x20,A]
divs.l (ext_pci:b,%pc,%d2.w), %d0:%d1
; ENC: divul.l (4,%pc,%a3.L), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7b,0x10,0x00,0xb8,0x04]
divul.l (4,%pc,%a3.l), %d0:%d1
; ENC: divu.l (ext_pcui,%pc,%d2.L), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7b,0x14,0x00,0x28,A]
divu.l (ext_pcui:b,%pc,%d2.l), %d0:%d1

; Check the signed displacement limits and both brief-index displacement
; endpoints, as well as an absolute-short symbol relocation.
; ENC: divsl.l (32767,%pc), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7a,0x18,0x00,0x7f,0xff]
divsl.l 32767(%pc), %d0:%d1
; ENC: divs.l (-32768,%pc), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7a,0x1c,0x00,0x80,0x00]
divs.l -32768(%pc), %d0:%d1
; ENC: divul.l (127,%pc,%d0.W), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7b,0x10,0x00,0x00,0x7f]
divul.l (127,%pc,%d0.w), %d0:%d1
; ENC: divu.l (-128,%pc,%d1.L), %d0:%d1
; ENC-SAME: encoding: [0x4c,0x7b,0x14,0x00,0x18,0x80]
divu.l (-128,%pc,%d1.l), %d0:%d1
; ENC: divsl.l ext_absw:w, %d0:%d1
; ENC-SAME: encoding: [0x4c,0x78,0x18,0x00,A,A]
divsl.l ext_absw:w, %d0:%d1

; DIS: divsl.l $7fff:w, %d0:%d1
; DIS: divs.l $8000:w, %d0:%d1
; DIS: divul.l $ffffffff:l, %d0:%d1
; DIS: divu.l $0:l, %d0:%d1
; DIS: divsl.l (8,%pc), %d0:%d1
; DIS: divs.l (0,%pc), %d0:%d1
; DIS: divul.l (8,%pc), %d0:%d1
; DIS: divu.l (0,%pc), %d0:%d1
; DIS: divsl.l (4,%pc,%d2.W), %d0:%d1
; DIS: divs.l (0,%pc,%d2.W), %d0:%d1
; DIS: divul.l (4,%pc,%a3.L), %d0:%d1
; DIS: divu.l (0,%pc,%d2.L), %d0:%d1
; DIS: divsl.l (32767,%pc), %d0:%d1
; DIS: divs.l (-32768,%pc), %d0:%d1
; DIS: divul.l (127,%pc,%d0.W), %d0:%d1
; DIS: divu.l (-128,%pc,%d1.L), %d0:%d1
; DIS: divsl.l $0:w, %d0:%d1

; RELOC: 0x18 R_68K_32 ext_abs 0x0
; RELOC: 0x26 R_68K_PC16 ext_pcd 0x0
; RELOC: 0x32 R_68K_PC16 ext_pcu 0x0
; RELOC: 0x3F R_68K_PC8 ext_pci 0x1
; RELOC: 0x4B R_68K_PC8 ext_pcui 0x1
; RELOC: 0x68 R_68K_16 ext_absw 0x0
