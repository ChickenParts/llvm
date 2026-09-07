# REQUIRES: m68k
## GNU ld spells the m68k ELF emulation "m68kelf"; accept the same name so that
## build systems driving ld.lld directly with -m, and clang's own driver (which
## derives -m m68kelf for m68k targets), can select the target explicitly.

# RUN: llvm-mc -filetype=obj -triple=m68k %s -o %t.o
# RUN: ld.lld -m m68kelf --image-base=0x1000 -e _start -Ttext=0x1000 %t.o -o %t.out
# RUN: llvm-readobj --file-headers %t.out | FileCheck %s

## A spelling GNU ld does not use must still be rejected, so that a typo fails
## loudly instead of falling back to inference from the input file.
# RUN: not ld.lld -m elf32m68k %t.o -o /dev/null 2>&1 | FileCheck --check-prefix=ERR %s

## An emulation naming a different target must lose to neither silence nor the
## input: a mismatched -m is an error, not a quietly-honoured override.
# RUN: not ld.lld -m elf_i386 %t.o -o /dev/null 2>&1 | FileCheck --check-prefix=MISMATCH %s

# CHECK:      Class: 32-bit
# CHECK:      DataEncoding: BigEndian
# CHECK:      Machine: EM_68K (0x4)

# ERR: unknown emulation: elf32m68k

# MISMATCH: is incompatible with

.text
.globl _start
_start:
  nop
