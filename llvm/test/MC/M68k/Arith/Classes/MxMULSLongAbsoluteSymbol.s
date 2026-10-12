| RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC
| RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %s -o - | llvm-readobj --relocations - | FileCheck %s --check-prefix=RELOC

| An unresolved absolute symbol has no known 16-bit range. The unqualified
| long multiply must therefore use the full 32-bit absolute extension.
| ENC: muls.l _framebytewidth, %d7
| ENC-SAME: encoding: [0x4c,0x39,0x78,0x00,A,A,A,A]
| ENC-SAME: fixup A - offset: 4, value: _framebytewidth, kind: FK_Data_4
muls.l _framebytewidth, %d7

| RELOC: 0x4 0 2 1 GENERIC_RELOC_VANILLA 0 _framebytewidth
