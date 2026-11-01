# RUN: llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=m68k -mcpu=M68040 -filetype=obj %s -o %t
# RUN: llvm-objdump -d --mcpu=M68040 %t | FileCheck %s --check-prefix=DIS

# The fused Sun spelling duplicates the one FP register in both native fields.
fnegx fp0
# CHECK: fneg.x %fp0, %fp0 | encoding: [0xf2,0x00,0x00,0x1a]
# DIS: fneg.x %fp0, %fp0
fnegx fp1
# CHECK: fneg.x %fp1, %fp1 | encoding: [0xf2,0x00,0x04,0x9a]
# DIS: fneg.x %fp1, %fp1
fnegx %fp2,%fp3
# CHECK: fneg.x %fp2, %fp3 | encoding: [0xf2,0x00,0x09,0x9a]
# DIS: fneg.x %fp2, %fp3
