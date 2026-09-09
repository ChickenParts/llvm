# RUN: llvm-mc -triple=ia16-pc-msdos-omf -filetype=obj %s -o %t.o
# RUN: llvm-readobj -r %t.o | FileCheck %s

# OMF far calls use ordinary OFFSET16/BASE fixups, never GNU ELF auxiliaries
# or literal R_386_SUB16 relocations. The addend belongs only to the offset.
lcallw $callee@SEG16, $callee+6

# CHECK: Offset: 0x1
# CHECK-NEXT: Location: 1
# CHECK-NEXT: SelfRelative: No
# CHECK-NEXT: TargetMethod: EXTERNAL
# CHECK-NEXT: Target: callee
# CHECK-NEXT: Displacement: 0x6
# CHECK: Offset: 0x3
# CHECK-NEXT: Location: 2
# CHECK-NEXT: SelfRelative: No
# CHECK-NEXT: TargetMethod: EXTERNAL
# CHECK-NEXT: Target: callee
