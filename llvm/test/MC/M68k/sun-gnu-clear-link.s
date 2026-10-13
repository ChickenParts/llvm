# RUN: llvm-mc -triple=m68k-unknown-linux-gnu -mcpu=M68020 \
# RUN:   -show-encoding %s | FileCheck %s

# The old Sun/GNU dialect fuses the size suffix into CLR's mnemonic and uses
# unsuffixed LINK for the 16-bit form.
# CHECK: encoding: [0x42,0x02]
clrb d2
# CHECK: encoding: [0x42,0x42]
clrw d2
# CHECK: encoding: [0x42,0x82]
clrl d2

# CHECK: encoding: [0x4e,0x56,0x00,0x00]
link a6,#0

# Canonical spelling stays accepted alongside the legacy aliases.
# CHECK: encoding: [0x42,0x41]
clr.w %d1
# CHECK: encoding: [0x4e,0x56,0x00,0x00]
link.w %a6,#0
