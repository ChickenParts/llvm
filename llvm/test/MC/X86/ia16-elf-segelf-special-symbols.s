# RUN: llvm-mc -triple ia16-none-elf -filetype=obj %s -o %t.o
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=BSS-BANG
# RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=BSS-AMP
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=COMMON-BANG
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=COMMON-AMP
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=LOCAL-ABS-BANG
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=LOCAL-ABS-AMP
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=GLOBAL-ABS-BANG
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=GLOBAL-ABS-AMP
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=GLOBAL-UNDEF-BANG
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=GLOBAL-UNDEF-AMP
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=WEAK-UNDEF-BANG
# RUN: llvm-readobj --symbols %t.o | FileCheck %s --check-prefix=WEAK-UNDEF-AMP

# External common symbols use weak auxiliaries at offset zero in read-only BSS
# companion sections.
# BSS-BANG: Name: .bss!
# BSS-BANG: Type: SHT_PROGBITS
# BSS-BANG: Flags [
# BSS-BANG-DAG: SHF_ALLOC
# BSS-BANG-NOT: SHF_WRITE
# BSS-BANG: ]
# BSS-BANG: Size: {{(0|0x0)}}

# BSS-AMP: Name: .bss&
# BSS-AMP: Type: SHT_PROGBITS
# BSS-AMP: Flags [
# BSS-AMP-DAG: SHF_ALLOC
# BSS-AMP-NOT: SHF_WRITE
# BSS-AMP: ]
# BSS-AMP: Size: {{(0|0x0)}}

# COMMON-BANG: Name: common_target!
# COMMON-BANG-NEXT: Value: 0x0
# COMMON-BANG-NEXT: Size: 0
# COMMON-BANG-NEXT: Binding: Weak
# COMMON-BANG-NEXT: Type: None
# COMMON-BANG: Section: .bss!

# COMMON-AMP: Name: common_target&
# COMMON-AMP-NEXT: Value: 0x0
# COMMON-AMP-NEXT: Size: 0
# COMMON-AMP-NEXT: Binding: Weak
# COMMON-AMP-NEXT: Type: None
# COMMON-AMP: Section: .bss&

# Local absolute symbols receive local absolute-zero auxiliaries.
# LOCAL-ABS-BANG: Name: local_absolute!
# LOCAL-ABS-BANG-NEXT: Value: 0x0
# LOCAL-ABS-BANG-NEXT: Size: 0
# LOCAL-ABS-BANG-NEXT: Binding: Local
# LOCAL-ABS-BANG-NEXT: Type: None
# LOCAL-ABS-BANG: Section: Absolute

# LOCAL-ABS-AMP: Name: local_absolute&
# LOCAL-ABS-AMP-NEXT: Value: 0x0
# LOCAL-ABS-AMP-NEXT: Size: 0
# LOCAL-ABS-AMP-NEXT: Binding: Local
# LOCAL-ABS-AMP-NEXT: Type: None
# LOCAL-ABS-AMP: Section: Absolute

# Global absolute symbols cannot name a segment base, so GNU SEGELF exposes
# weak undefined auxiliaries instead.
# GLOBAL-ABS-BANG: Name: global_absolute!
# GLOBAL-ABS-BANG-NEXT: Value: 0x0
# GLOBAL-ABS-BANG-NEXT: Size: 0
# GLOBAL-ABS-BANG-NEXT: Binding: Weak
# GLOBAL-ABS-BANG-NEXT: Type: None
# GLOBAL-ABS-BANG: Section: Undefined

# GLOBAL-ABS-AMP: Name: global_absolute&
# GLOBAL-ABS-AMP-NEXT: Value: 0x0
# GLOBAL-ABS-AMP-NEXT: Size: 0
# GLOBAL-ABS-AMP-NEXT: Binding: Weak
# GLOBAL-ABS-AMP-NEXT: Type: None
# GLOBAL-ABS-AMP: Section: Undefined

# Ordinary undefined bindings are mirrored onto both auxiliary families.
# GLOBAL-UNDEF-BANG: Name: global_undefined!
# GLOBAL-UNDEF-BANG-NEXT: Value: 0x0
# GLOBAL-UNDEF-BANG-NEXT: Size: 0
# GLOBAL-UNDEF-BANG-NEXT: Binding: Global
# GLOBAL-UNDEF-BANG-NEXT: Type: None
# GLOBAL-UNDEF-BANG: Section: Undefined

# GLOBAL-UNDEF-AMP: Name: global_undefined&
# GLOBAL-UNDEF-AMP-NEXT: Value: 0x0
# GLOBAL-UNDEF-AMP-NEXT: Size: 0
# GLOBAL-UNDEF-AMP-NEXT: Binding: Global
# GLOBAL-UNDEF-AMP-NEXT: Type: None
# GLOBAL-UNDEF-AMP: Section: Undefined

# WEAK-UNDEF-BANG: Name: weak_undefined!
# WEAK-UNDEF-BANG-NEXT: Value: 0x0
# WEAK-UNDEF-BANG-NEXT: Size: 0
# WEAK-UNDEF-BANG-NEXT: Binding: Weak
# WEAK-UNDEF-BANG-NEXT: Type: None
# WEAK-UNDEF-BANG: Section: Undefined

# WEAK-UNDEF-AMP: Name: weak_undefined&
# WEAK-UNDEF-AMP-NEXT: Value: 0x0
# WEAK-UNDEF-AMP-NEXT: Size: 0
# WEAK-UNDEF-AMP-NEXT: Binding: Weak
# WEAK-UNDEF-AMP-NEXT: Type: None
# WEAK-UNDEF-AMP: Section: Undefined

.comm common_target,4,2

.set local_absolute, 0x1234

.globl global_absolute
.set global_absolute, 0x5678

.globl global_undefined
.weak weak_undefined
