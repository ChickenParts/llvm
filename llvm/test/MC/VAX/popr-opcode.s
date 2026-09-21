# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -show-encoding %s | FileCheck %s

# GNU as 2.45 encodes POPR with opcode 0xba; 0xbc is CHMK.
# CHECK: popr $1 # encoding: [0xba,0x01]
  popr $1
