# REQUIRES: vax-registered-target
# RUN: not llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o /dev/null 2>&1 | FileCheck %s

# A locally resolved PC8 displacement must fit its signed byte field.
brb 1f
.space 128
1:
# CHECK: error: out of range pc-relative fixup value

# A locally resolved PC16 displacement must fit its signed word field.
brw 2f
.space 32768
2:
# CHECK: error: out of range pc-relative fixup value

# A branch after two encoded operands still measures from the field end.
bbssi $64, (%r1), 3f
.space 128
3:
# CHECK: error: out of range pc-relative fixup value
