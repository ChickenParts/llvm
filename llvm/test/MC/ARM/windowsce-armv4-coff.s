# RUN: llvm-mc -triple=armv4-unknown-windowsce -mcpu=strongarm1100 -filetype=obj -o %t.obj %s
# RUN: llvm-readobj --file-headers --relocations --expand-relocs %t.obj | FileCheck %s --check-prefix=OBJ
# RUN: llvm-readobj --hex-dump=.text %t.obj | FileCheck %s --check-prefix=TEXT
# RUN: llvm-readobj --unwind %t.obj | FileCheck %s --check-prefix=UNWIND
# RUN: llvm-objdump --mcpu=strongarm1100 -d %t.obj | FileCheck %s --check-prefix=DIS

.text
.globl call_external
.globl external
call_external:
  bl external
  mov r0, r0
  mov pc, lr

# OBJ: Machine: IMAGE_FILE_MACHINE_ARM
# OBJ: Type: IMAGE_REL_ARM_BRANCH24

# The A32 branch relocation has an implicit addend of zero. The linker adds
# the architectural PC bias when applying IMAGE_REL_ARM_BRANCH24.
# TEXT: Hex dump of section '.text':
# TEXT-NEXT: 0x00000000 000000eb 0000a0e1 0ef0a0e1

# UNWIND-NOT: unsupported Image Machine

# DIS-LABEL: <call_external>:
# DIS-NEXT: bl
# DIS-NEXT: mov r0, r0
# DIS-NEXT: mov pc, lr
