; RUN: llvm-mc -triple=m68k -mcpu=M68040 -motorola-integers \
; RUN:   -m68k-register-prefix-optional \
; RUN:   -show-encoding %s | FileCheck %s --check-prefix=ENC
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -motorola-integers \
; RUN:   -m68k-register-prefix-optional \
; RUN:   -filetype=obj %s -o %t.o
; RUN: llvm-objdump -d --mcpu=M68040 %t.o | FileCheck %s --check-prefix=DIS
; RUN: split-file %s %t
; RUN: llvm-mc -triple=m68k -mcpu=M68040 -motorola-integers \
; RUN:   -filetype=obj %t/roundtrip.s -o %t.roundtrip.o
; RUN: llvm-objdump -d --no-show-raw-insn --mcpu=M68040 %t.roundtrip.o \
; RUN:   | sed -n 's/^[[:space:]]*[[:xdigit:]][[:xdigit:]]*:[[:space:]]*//p' \
; RUN:   | llvm-mc -triple=m68k -mcpu=M68040 -motorola-integers \
; RUN:       -show-encoding \
; RUN:   | FileCheck %s --check-prefix=ROUNDTRIP

; The source-format field is independent of the arithmetic opmode. Cover all
; three IEEE/extended formats across the memory EA set used by FPSP.

; ENC: fadd.s (%a0), %fp0
; ENC-SAME: encoding: [0xf2,0x10,0x44,0x22]
; DIS: fadd.s (%a0), %fp0
fadd.s (%a0), %fp0

; ENC: fadd.d (%a1)+, %fp1
; ENC-SAME: encoding: [0xf2,0x19,0x54,0xa2]
; DIS: fadd.d (%a1)+, %fp1
fadd.d (%a1)+, %fp1

; ENC: fadd.x -(%a2), %fp2
; ENC-SAME: encoding: [0xf2,0x22,0x49,0x22]
; DIS: fadd.x -(%a2), %fp2
fadd.x -(%a2), %fp2

; ENC: fadd.s (16,%a3), %fp3
; ENC-SAME: encoding: [0xf2,0x2b,0x45,0xa2,0x00,0x10]
; DIS: fadd.s (16,%a3), %fp3
fadd.s 16(%a3), %fp3

; An unqualified Sun index defaults to a long index register.
; ENC: fadd.d (0,%a4,%d3), %fp4
; ENC-SAME: encoding: [0xf2,0x34,0x56,0x22,0x38,0x00]
; DIS: fadd.d (0,%a4,%d3), %fp4
faddd a4@(d3),fp4

; ENC: fadd.s (6,%pc,%d1*2), %fp6
; ENC-SAME: encoding: [0xf2,0x3b,0x47,0x22,0x1a,0x06]
; DIS: fadd.s (6,%pc,%d1*2), %fp6
fadd.s pc@(6,d1:l:2),fp6

; ENC: fadd.d $1234:w, %fp7
; ENC-SAME: encoding: [0xf2,0x38,0x57,0xa2,0x12,0x34]
; DIS: fadd.d $1234:w, %fp7
fadd.d 0x1234:w,fp7

; ENC: fadd.x $12345678:l, %fp0
; ENC-SAME: encoding: [0xf2,0x39,0x48,0x22,0x12,0x34,0x56,0x78]
; DIS: fadd.x $12345678:l, %fp0
fadd.x 0x12345678:l,fp0

; Each operation uses its own opmode while retaining S/D/X source formats.
; ENC: fsub.s (%a0), %fp1
; ENC-SAME: encoding: [0xf2,0x10,0x44,0xa8]
; DIS: fsub.s (%a0), %fp1
fsub.s (%a0), %fp1

; ENC: fsub.d (4,%a1), %fp2
; ENC-SAME: encoding: [0xf2,0x29,0x55,0x28,0x00,0x04]
; DIS: fsub.d (4,%a1), %fp2
fsubd a1@(4),fp2

; ENC: fmul.s (%a0)+, %fp1
; ENC-SAME: encoding: [0xf2,0x18,0x44,0xa3]
; DIS: fmul.s (%a0)+, %fp1
fmul.s (%a0)+, %fp1

; ENC: fmul.d (0,%a1,%d2), %fp2
; ENC-SAME: encoding: [0xf2,0x31,0x55,0x23,0x28,0x00]
; DIS: fmul.d (0,%a1,%d2), %fp2
fmul.d a1@(d2),fp2

; ENC: fmul.x -(%a3), %fp3
; ENC-SAME: encoding: [0xf2,0x23,0x49,0xa3]
; DIS: fmul.x -(%a3), %fp3
fmul.x -(%a3), %fp3

; Original FPSP indexed spelling `fmulx a1@(d3),fp1` selects an extended
; source and preserves the legacy long index default.
; ENC: fmul.x (0,%a1,%d3), %fp1
; ENC-SAME: encoding: [0xf2,0x31,0x48,0xa3,0x38,0x00]
; DIS: fmul.x (0,%a1,%d3), %fp1
fmulx a1@(d3),fp1

; The matching original preincrement spelling keeps its source format X.
; ENC: fsub.x (%a1)+, %fp0
; ENC-SAME: encoding: [0xf2,0x19,0x48,0x28]
; DIS: fsub.x (%a1)+, %fp0
fsubx a1@+,fp0

; ENC: fdiv.d $12345678:l, %fp5
; ENC-SAME: encoding: [0xf2,0x39,0x56,0xa0,0x12,0x34,0x56,0x78]
; DIS: fdiv.d $12345678:l, %fp5
fdiv.d 0x12345678:l,fp5

; ENC: fdiv.x (8,%a6), %fp6
; ENC-SAME: encoding: [0xf2,0x2e,0x4b,0x20,0x00,0x08]
; DIS: fdiv.x (8,%a6), %fp6
fdiv.x 8(%a6), %fp6

; ENC: fcmp.s (%a0), %fp0
; ENC-SAME: encoding: [0xf2,0x10,0x44,0x38]
; DIS: fcmp.s (%a0), %fp0
fcmp.s (%a0), %fp0

; ENC: fcmp.d (%a1)+, %fp1
; ENC-SAME: encoding: [0xf2,0x19,0x54,0xb8]
; DIS: fcmp.d (%a1)+, %fp1
fcmp.d (%a1)+, %fp1

; ENC: fcmp.x $12345678:l, %fp2
; ENC-SAME: encoding: [0xf2,0x39,0x49,0x38,0x12,0x34,0x56,0x78]
; DIS: fcmp.x $12345678:l, %fp2
fcmp.x 0x12345678:l,fp2

; Single-format immediate operands are 32-bit patterns, not host floats.
; The Sun suffix spellings below exercise the same canonical MC records.
; ENC: fadd.s #1065353216, %fp0
; ENC-SAME: encoding: [0xf2,0x3c,0x44,0x22,0x3f,0x80,0x00,0x00]
; DIS: fadd.s #1065353216, %fp0
fadds #0x3f800000,fp0

; ENC: fsub.s #2147483648, %fp1
; ENC-SAME: encoding: [0xf2,0x3c,0x44,0xa8,0x80,0x00,0x00,0x00]
; DIS: fsub.s #2147483648, %fp1
fsubs #0x80000000,fp1

; ENC: fmul.s #4294967295, %fp2
; ENC-SAME: encoding: [0xf2,0x3c,0x45,0x23,0xff,0xff,0xff,0xff]
; DIS: fmul.s #4294967295, %fp2
fmuls #0xffffffff,fp2

; ENC: fdiv.s #1056964608, %fp3
; ENC-SAME: encoding: [0xf2,0x3c,0x45,0xa0,0x3f,0x00,0x00,0x00]
; DIS: fdiv.s #1056964608, %fp3
fdivs #0x3f000000,fp3

; ENC: fcmp.s #3338665984, %fp4
; ENC-SAME: encoding: [0xf2,0x3c,0x46,0x38,0xc7,0x00,0x00,0x00]
; DIS: fcmp.s #3338665984, %fp4
fcmps #0xc7000000,fp4

; ROUNDTRIP: fadd.s (%a0), %fp0
; ROUNDTRIP-SAME: encoding: [0xf2,0x10,0x44,0x22]
; ROUNDTRIP: fadd.d (%a1)+, %fp1
; ROUNDTRIP-SAME: encoding: [0xf2,0x19,0x54,0xa2]
; ROUNDTRIP: fadd.x -(%a2), %fp2
; ROUNDTRIP-SAME: encoding: [0xf2,0x22,0x49,0x22]
; ROUNDTRIP: fadd.s #1065353216, %fp0
; ROUNDTRIP-SAME: encoding: [0xf2,0x3c,0x44,0x22,0x3f,0x80,0x00,0x00]
; ROUNDTRIP: fmul.s #4294967295, %fp2
; ROUNDTRIP-SAME: encoding: [0xf2,0x3c,0x45,0x23,0xff,0xff,0xff,0xff]

; The M68040 GNU printer uses syntax that the parser treats as full PC-indexed
; addressing. Keep the object round-trip on forms with a canonical reassembly
; spelling; PC brief-index forms are round-tripped in their M68000 fixture.
;--- roundtrip.s
fadd.s (%a0), %fp0
fadd.d (%a1)+, %fp1
fadd.x -(%a2), %fp2
fadd.s #0x3f800000, %fp0
fmul.s #0xffffffff, %fp2
