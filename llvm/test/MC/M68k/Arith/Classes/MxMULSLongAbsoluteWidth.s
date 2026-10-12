| RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -show-encoding %s | FileCheck %s --check-prefix=ENC
| RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -filetype=obj %s -o - | llvm-readobj --relocations - | FileCheck %s --check-prefix=RELOC

| Explicit absolute width suffixes remain available when callers need to
| request a short relocation or make the 32-bit form unambiguous.
| ENC: muls.l _short_abs:w, %d7
| ENC-SAME: encoding: [0x4c,0x38,0x78,0x00,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _short_abs, kind: FK_Data_2
muls.l _short_abs:w, %d7

| ENC: muls.l _long_abs:l, %d7
| ENC-SAME: encoding: [0x4c,0x39,0x78,0x00,A,A,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _long_abs, kind: FK_Data_4
muls.l _long_abs:l, %d7

| ENC: mulu.l _short_pair:w, %d1:%d0
| ENC-SAME: encoding: [0x4c,0x38,0x04,0x01,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _short_pair, kind: FK_Data_2
mulu.l _short_pair:w, %d1:%d0

| ENC: mulu.l _long_pair:l, %d1:%d0
| ENC-SAME: encoding: [0x4c,0x39,0x04,0x01,A,A,A,A]
| ENC-NEXT: |   fixup A - offset: 4, value: _long_pair, kind: FK_Data_4
mulu.l _long_pair:l, %d1:%d0

| RELOC-DAG: 0x4 0 1 1 GENERIC_RELOC_VANILLA 0 _short_abs
| RELOC-DAG: 0xA 0 2 1 GENERIC_RELOC_VANILLA 0 _long_abs
| RELOC-DAG: 0x12 0 1 1 GENERIC_RELOC_VANILLA 0 _short_pair
| RELOC-DAG: 0x18 0 2 1 GENERIC_RELOC_VANILLA 0 _long_pair

| Preserve automatic absolute-width selection for constants: signed 16-bit
| addresses remain short, while values outside that range use absolute long.
| ENC: muls.l $7fff:w, %d7
| ENC-SAME: encoding: [0x4c,0x38,0x78,0x00,0x7f,0xff]
muls.l 0x7fff, %d7

| ENC: muls.l $8000:l, %d7
| ENC-SAME: encoding: [0x4c,0x39,0x78,0x00,0x00,0x00,0x80,0x00]
muls.l 0x8000, %d7
