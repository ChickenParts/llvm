| RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC
| RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %s -o - | llvm-readobj --relocations - | FileCheck %s --check-prefix=RELOC

| An unresolved absolute symbol has no known 16-bit range. Unqualified
| long multiply operands must therefore use the full 32-bit absolute extension.
| ENC: muls.l _framebytewidth:l, %d7
| ENC-SAME: encoding: [0x4c,0x39,0x78,0x00,A,A,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _framebytewidth, kind: FK_Data_4
muls.l _framebytewidth, %d7

| The same absolute-width selection applies to scalar/pair destinations and
| signed/unsigned multiplies.
| ENC: muls.l _signed_pair_abs:l, %d1:%d0
| ENC-SAME: encoding: [0x4c,0x39,0x0c,0x01,A,A,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _signed_pair_abs, kind: FK_Data_4
muls.l _signed_pair_abs, %d1:%d0

| ENC: mulu.l _unsigned_abs:l, %d0
| ENC-SAME: encoding: [0x4c,0x39,0x00,0x00,A,A,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _unsigned_abs, kind: FK_Data_4
mulu.l _unsigned_abs, %d0

| ENC: mulu.l _unsigned_pair_abs:l, %d1:%d0
| ENC-SAME: encoding: [0x4c,0x39,0x04,0x01,A,A,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _unsigned_pair_abs, kind: FK_Data_4
mulu.l _unsigned_pair_abs, %d1:%d0

| RELOC-DAG: 0x4 0 2 1 GENERIC_RELOC_VANILLA 0 _framebytewidth
| RELOC-DAG: 0xC 0 2 1 GENERIC_RELOC_VANILLA 0 _signed_pair_abs
| RELOC-DAG: 0x14 0 2 1 GENERIC_RELOC_VANILLA 0 _unsigned_abs
| RELOC-DAG: 0x1C 0 2 1 GENERIC_RELOC_VANILLA 0 _unsigned_pair_abs
