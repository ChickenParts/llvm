# RUN: llvm-mc -triple=i386-pc-msdosdjgpp -filetype=obj %s -o %t
# RUN: llvm-readobj --file-headers --relocations %t | FileCheck %s
# RUN: llvm-objdump -s --section=.text %t | FileCheck %s --check-prefix=BYTES
# RUN: not llvm-mc -triple=i386-pc-msdosdjgpp -filetype=obj --defsym BAD=1 %s -o %t.bad 2>&1 | FileCheck %s --check-prefix=BAD

# CHECK: Format: COFF-i386
# CHECK: 0x2 IMAGE_REL_I386_REL32 _external
# CHECK: 0x6 IMAGE_REL_I386_DIR32 _data
# CHECK: 0xA IMAGE_REL_I386_DIR32 _undefined

# An i386 GO32 DISP32 fixup at offset 2 includes -6 in the field. The same
# relocation number in PE/COFF would carry zero. GO32 also stores the original
# value of a defined symbol in an absolute relocation field. _data is at +4.
# BYTES: 0000 90e8faff ffff0700 00000800 0000

        .text
        nop
        calll _external
        .long _data + 3
        .long _undefined + 8
        .data
        .long 0
        .globl _data
_data:
        .long 42

        .ifdef BAD
        .rva _external
# BAD: error: unsupported GO32 COFF relocation
        .endif
