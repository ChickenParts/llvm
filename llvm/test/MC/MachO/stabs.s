# REQUIRES: m68k-registered-target
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/stabs.s -o %t/nextstep.o
# RUN: llvm-readobj --file-headers --symbols %t/nextstep.o | FileCheck %s --check-prefix=FIELDS --implicit-check-not='Dysymtab {'
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/stabs.s -o %t/generic.o
# RUN: llvm-readobj --symbols --macho-dysymtab %t/generic.o | FileCheck %s --check-prefixes=FIELDS,DYNSYM
# RUN: not llvm-mc -triple=x86_64-unknown-linux-gnu -filetype=obj %t/stabs.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ELF
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=asm %t/stabs.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ASM
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/unsupported-type.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=TYPE
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/out-of-range.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/undefined-alias.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ALIAS
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/wide-absolute.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=VALUE-RANGE
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/missing-value.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=MISSING

# FIELDS: Name: nextstep.s
# FIELDS-NEXT: Type: SymDebugTable (0x64)
# FIELDS-NEXT: Section:  (0x1)
# FIELDS-NEXT: RefType: ReferenceFlagPrivateUndefinedNonLazy (0x4)
# FIELDS-NEXT: Flags [ (0x1230)
# FIELDS-NEXT: ]
# FIELDS-NEXT: Value: 0x4
# FIELDS: Name: _mark
# FIELDS-NEXT: Type: SymDebugTable (0x24)
# FIELDS-NEXT: Section:  (0x1)
# FIELDS-NEXT: RefType: ReferenceFlagPrivateUndefinedLazy (0x5)
# FIELDS-NEXT: Flags [ (0x0)
# FIELDS-NEXT: ]
# FIELDS-NEXT: Value: 0x6
# FIELDS: Name: absolute
# FIELDS-NEXT: Type: SymDebugTable (0x64)
# FIELDS-NEXT: Section:  (0x0)
# FIELDS-NEXT: RefType: ReferenceFlagUndefinedLazy (0x1)
# FIELDS-NEXT: Flags [ (0x4320)
# FIELDS-NEXT: ]
# FIELDS-NEXT: Value: 0x12345678

# DYNSYM: Dysymtab {
# DYNSYM-NEXT: ilocalsym: 0
# DYNSYM-NEXT: nlocalsym: 3

# ELF: error: STABS directives are only supported for Mach-O object output
# ASM: error: STABS directives are only supported for Mach-O object output
# TYPE: error: unsupported .stabs type 128
# RANGE: error: .stabs n_other value out of range [0, 255]
# ALIAS: error: undefined symbol in .stabs value expression
# VALUE-RANGE: error: .stabs value is out of range for 32-bit Mach-O n_value
# MISSING: error: expected expression

#--- stabs.s
.stabs "nextstep.s",100,7,0x1234,Ltext
.stabs "_mark",36,9,5,_mark
.stabs "absolute",100,11,0x4321,0x12345678
.text
.space 4
Ltext:
.space 2
.globl _mark
_mark:
.byte 0

#--- unsupported-type.s
.stabs "unsupported",128,0,0,0

#--- out-of-range.s
.stabs "out-of-range",100,256,0,0

#--- missing-value.s
.stabs "missing-value",100,0,0,

#--- undefined-alias.s
.set stab_alias,missing
.stabs "undefined-alias",100,0,0,stab_alias

#--- wide-absolute.s
.stabs "wide-absolute",100,0,0,0x100000000
