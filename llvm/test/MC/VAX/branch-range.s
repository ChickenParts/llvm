# REQUIRES: vax-registered-target
# RUN: llvm-mc -triple=vax-unknown-elf -filetype=obj %s -o /dev/null

# PC8 fields encode signed displacements from the byte after the field.
brb 1f
.space 127
1: nop

2:
.space 126
brb 2b

# PC16 fields use the same field-end base and accept both signed limits.
brw 3f
.space 32767
3: nop

4:
.space 32765
brw 4b
