# RUN: not llvm-mc -triple=m68k -mcpu=M68040 -show-encoding %s 2>&1 | FileCheck %s
fnegx d0
# CHECK: error:
fnegx a0@
# CHECK: error:
fnegx fp0,fp1,fp2
# CHECK: error:
fneg.x %fp0
# CHECK: error:
