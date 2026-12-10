# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o %t
# RUN: llvm-objdump -s -j .text %t | FileCheck %s --check-prefix=BYTES
# RUN: llvm-objdump -d %t | FileCheck %s --check-prefix=DIS
# RUN: llvm-readobj -r %t | FileCheck %s --check-prefix=RELOC

# Mixed operand widths use extended immediates, not just short literals.
.text
rei
bpt
rsb
ldpctx
svpctx
xfc
chmk $256
chme $257
chms $258
chmu $259
movpsl %r0
bispsw $256
bicpsw $257
prober $128, $256, (%r1)
probew $129, $257, (%r2)
insque (%r1), (%r2)
remque (%r1), %r0
insqhi (%r1), (%r2)
insqti (%r1), (%r2)
remqhi (%r2), %r0
remqti (%r2), %r0
adawi $256, (%r1)
bbs $64, (%r1), 1f
bbc $65, (%r1), 1f
bbssi $66, (%r1), 1f
bbcci $67, (%r1), 1f
sobgeq %r1, 1f
aoblss $256, %r2, 1f
1:
bbs $0, (%r1), 1b
movc3 $256, (%r1), (%r2)
movc5 $256, (%r1), $128, $257, (%r2)
cmpc3 $256, (%r1), (%r2)
locc $128, $256, (%r1)
movtuc $256, (%r1), $128, (%r2), $257, (%r3)
crc (%r1), $256, $257, (%r2)
index $256, $257, $258, $259, $260, %r1
emul %r0, %r1, $256, %r2
ediv %r0, $0x123456789, %r3, %r4
ashq $64, $0x123456789, %r2
casel %r0, $256, $257
ffs $256, $128, %r0, %r1

2: sobgtr %r0, 2b
callg (%r1), (%r2)
movc3 $256, (%r1)+, 4096

.section .text.branch,"ax"
bbssi $3, (%r1), external
aoblss $128, %r2, external+2
# RELOC: R_VAX_PC8 external 0x0
# RELOC: R_VAX_PC8 external 0x2
# BYTES: 0000 02030506 07fcbc8f 0001bd8f 0101be8f
# BYTES: 0010 0201bf8f 0301dc50 b88f0001 b98f0101
# BYTES: 0020 0c8f808f 0001610d 8f818f01 01620e61
# BYTES: 0030 620f6150 5c61625d 61625e62 505f6250
# BYTES: 0040 588f0001 61e08f40 00000061 23e18f41
# BYTES: 0050 00000061 1be68f42 00000061 13e78f43
# BYTES: 0060 00000061 0bf45108 f28f0001 00005200
# BYTES: 0070 e00061fc 288f0001 61622c8f 0001618f
# BYTES: 0080 808f0101 62298f00 0161623a 8f808f00
# BYTES: 0090 01612f8f 0001618f 80628f01 01630b61
# BYTES: 00a0 8f000100 008f0101 620a8f00 0100008f
# BYTES: 00b0 01010000 8f020100 008f0301 00008f04
# BYTES: 00c0 01000051 7a50518f 00010000 527b508f
# BYTES: 00d0 89674523 01000000 5354798f 408f8967
# BYTES: 00e0 45230100 000052cf 508f0001 00008f01
# BYTES: 00f0 010000ea 8f000100 008f8050 51f550fd
# BYTES: 0100 fa616228 8f000181 9f001000 00
# DIS: rei
# DIS: bpt
# DIS: rsb
# DIS: ldpctx
# DIS: svpctx
# DIS: xfc
# DIS: chmk
# DIS: chme
# DIS: chms
# DIS: chmu
# DIS: movpsl
# DIS: bispsw
# DIS: bicpsw
# DIS: prober
# DIS: probew
# DIS: insque
# DIS: remque
# DIS: insqhi
# DIS: insqti
# DIS: remqhi
# DIS: remqti
# DIS: adawi
# DIS: bbs
# DIS: bbc
# DIS: bbssi
# DIS: bbcci
# DIS: sobgeq
# DIS: aoblss
# DIS: bbs
# DIS: movc3
# DIS: movc5
# DIS: cmpc3
# DIS: locc
# DIS: movtuc
# DIS: crc
# DIS: index
# DIS: emul
# DIS: ediv
# DIS: ashq
# DIS: casel
# DIS: ffs
# DIS: sobgtr
# DIS: callg
# DIS: movc3
