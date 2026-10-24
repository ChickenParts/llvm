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
# RUN: llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/forward-alias.s -o %t/forward-alias.o
# RUN: llvm-readobj --symbols %t/forward-alias.o | FileCheck %s --check-prefix=CHAIN
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/cyclic-alias.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=CYCLE
# RUN: llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/boundary-values.s -o %t/boundary-values.o
# RUN: llvm-readobj --symbols %t/boundary-values.o | FileCheck %s --check-prefix=BOUNDARY
# RUN: not llvm-mc -triple=m68k-unknown-nextstep -mcpu=M68040 -filetype=obj %t/below-minimum.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=LOW-RANGE
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/symbol-index-shift.s -o %t/symbol-index-shift.o
# RUN: llvm-readobj --relocations --expand-relocs --symbols --macho-dysymtab %t/symbol-index-shift.o | FileCheck %s --check-prefixes=INDEX,INDEX-RELOC
# RUN: llvm-readobj --macho-indirect-symbols %t/symbol-index-shift.o | FileCheck %s --check-prefix=INDEX-INDIRECT

# FIELDS: Name: nextstep.s
# FIELDS-NEXT: Type: SymDebugTable (0x64)
# FIELDS-NEXT: Section:  (0x1)
# FIELDS-NEXT: RefType: ReferenceFlagPrivateUndefinedNonLazy (0x4)
# FIELDS-NEXT: Flags [ (0x1230)
# FIELDS: ]
# FIELDS-NEXT: Value: 0x4
# FIELDS: Name: _mark
# FIELDS-NEXT: Type: SymDebugTable (0x24)
# FIELDS-NEXT: Section:  (0x1)
# FIELDS-NEXT: RefType: ReferenceFlagPrivateUndefinedLazy (0x5)
# FIELDS-NEXT: Flags [ (0x0)
# FIELDS: ]
# FIELDS-NEXT: Value: 0x6
# FIELDS: Name: absolute
# FIELDS-NEXT: Type: SymDebugTable (0x64)
# FIELDS-NEXT: Section:  (0x0)
# FIELDS-NEXT: RefType: ReferenceFlagUndefinedLazy (0x1)
# FIELDS-NEXT: Flags [ (0x4320)
# FIELDS: ]
# FIELDS-NEXT: Value: 0x12345678

# DYNSYM: Dysymtab {
# DYNSYM-NEXT: ilocalsym: 0
# DYNSYM-NEXT: nlocalsym: 3

# ELF: error: STABS directives are only supported for Mach-O object output
# ASM: error: STABS directives are only supported for Mach-O object output
# TYPE: error: unsupported .stabs type 129
# RANGE: error: .stabs n_other value out of range [0, 255]
# ALIAS: error: undefined symbol in .stabs value expression
# VALUE-RANGE: error: .stabs value is out of range for 32-bit Mach-O n_value
# MISSING: error: unknown token in expression
# CHAIN: Name: forward-alias
# CHAIN: Value: 0xA
# CYCLE: error: cyclic dependency detected for symbol
# BOUNDARY: Name: upper-bound
# BOUNDARY: Value: 0xFFFFFFFF
# BOUNDARY: Name: lower-bound
# BOUNDARY: Value: 0x80000000
# LOW-RANGE: error: .stabs value is out of range for 32-bit Mach-O n_value
# INDEX-RELOC: Symbol: _external (1)
# INDEX: Name: stab-index
# INDEX: Name: _external
# INDEX: nlocalsym: 1
# INDEX-INDIRECT: Symbol Index: 0x1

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
.stabs "unsupported",129,0,0,0

#--- out-of-range.s
.stabs "out-of-range",100,256,0,0

#--- missing-value.s
.stabs "missing-value",100,0,0,

#--- undefined-alias.s
.set stab_alias,missing
.stabs "undefined-alias",100,0,0,stab_alias

#--- wide-absolute.s
.stabs "wide-absolute",100,0,0,0x100000000

#--- forward-alias.s
.set first_alias, second_alias + 2
.set second_alias, Ltarget + 3
.stabs "forward-alias",100,0,0,first_alias
.text
.space 5
Ltarget:
.byte 0

#--- cyclic-alias.s
.set stab_cycle_a, stab_cycle_b
.set stab_cycle_b, stab_cycle_a
.stabs "cyclic-alias",100,0,0,stab_cycle_a

#--- boundary-values.s
.stabs "upper-bound",100,0,0,0xffffffff
.stabs "lower-bound",100,0,0,-0x80000000

#--- below-minimum.s
.stabs "below-minimum",100,0,0,-0x80000001

#--- symbol-index-shift.s
.stabs "stab-index",100,0,0,0x1234
.globl _external
.text
.long _external
.section __DATA,__nl_symbol_ptr,non_lazy_symbol_pointers
.indirect_symbol _external
.long 0
