# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -m68k-register-prefix-optional -show-encoding %s | FileCheck %s --check-prefix=ENC
# RUN: llvm-mc -triple=m68k-next-nextstep -mcpu=M68020 -m68k-register-prefix-optional -filetype=obj %s -o %t
# RUN: llvm-objdump -d --mcpu=M68020 %t | FileCheck %s --check-prefix=DIS

.text

# Original NeXT locore uses mixed register/immediate selectors in Sun syntax.
# ENC: bfclr (%a1){%d1:1}
# ENC-SAME: encoding: [0xec,0xd1,0x08,0x41]
bfclr a1@{d1:#1}
# ENC: bfset (%a1){%d1:1}
# ENC-SAME: encoding: [0xee,0xd1,0x08,0x41]
bfset a1@{d1:#1}
# ENC: bfclr (%sp){%d7:32}
# ENC-SAME: encoding: [0xec,0xd7,0x09,0xc0]
bfclr a7@{d7:#32}
# ENC: bfset (%a0){%d0:31}
# ENC-SAME: encoding: [0xee,0xd0,0x08,0x1f]
bfset a0@{d0:#31}

# Both Sun bare-register selectors and static Dn BFFFO assemble natively.
# ENC: bfffo %d0{17:2}, %d2
# ENC-SAME: encoding: [0xed,0xc0,0x24,0x42]
bfffo d0{#17:#2},d2
# ENC: bfffo mmu_status:l{0:6}, %d0
# ENC-SAME: encoding: [0xed,0xf9,0x00,0x06,A,A,A,A]
# ENC-NEXT: fixup A - offset: 4, value: mmu_status, kind: FK_Data_4
.globl mmu_status
bfffo mmu_status{#0:#6},d0

# DIS: bfclr (%a1){%d1:1}
# DIS: bfset (%a1){%d1:1}
# DIS: bfclr (%sp){%d7:32}
# DIS: bfset (%a0){%d0:31}
# DIS: bfffo %d0{17:2}, %d2
