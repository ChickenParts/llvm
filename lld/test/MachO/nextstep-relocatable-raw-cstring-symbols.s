# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/category.s -o %t/category.o
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj %t/provider.s -o %t/provider.o
# RUN: ld64.lld -arch m68k -r -no_objc_relative_method_lists --check-category-conflicts -o %t/partial.o %t/category.o %t/provider.o 2>&1 | FileCheck %s --check-prefix=COLLISION
# RUN: llvm-readobj --sections --relocations --symbols %t/partial.o | FileCheck %s --check-prefix=VALID
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj --defsym BAD_NEGATIVE_CSTRING_SYMBOL_ADDEND=1 %t/category.s -o %t/negative.o
# RUN: not ld64.lld -arch m68k -r -no_objc_relative_method_lists --check-category-conflicts -o %t/negative-partial.o %t/negative.o %t/provider.o 2>&1 | FileCheck %s --check-prefix=BOUNDS
# RUN: llvm-mc -triple=m68k-unknown-macho -mcpu=M68040 -filetype=obj --defsym BAD_OVERSIZED_CSTRING_SYMBOL_ADDEND=1 %t/category.s -o %t/oversized.o
# RUN: not ld64.lld -arch m68k -r -no_objc_relative_method_lists --check-category-conflicts -o %t/oversized-partial.o %t/oversized.o %t/provider.o 2>&1 | FileCheck %s --check-prefix=BOUNDS

# A defined symbol in an M68k NeXTSTEP relocatable CString remains a raw
# ConcatInputSection referent. Its signed relocation addend must be checked
# before using it as an offset into the literal bytes.
# VALID: Name: __objc_methname
# VALID: Size: 0xA
# VALID: Type: CStringLiterals (0x2)
# VALID: Section __objc_const {
# VALID-DAG: GENERIC_RELOC_VANILLA {{.*}} _external_suffix
# VALID-DAG: GENERIC_RELOC_VANILLA {{.*}} _external_suffix
# VALID: Name: _external_suffix
# BOUNDS: offset is outside the section
# COLLISION: warning: method '-fix' has conflicting definitions

#--- category.s
.section __DATA,__objc_catlist,regular,no_dead_strip
.long _test_category0
.long _test_category1

.section __DATA,__objc_const
.globl _test_category0
_test_category0:
.long .Lcategory0_name
.long _OBJC_CLASS_$_Missing
.long _test_methods0
.long 0
.long 0
.long 0
.long 0
.long 32

.globl _test_methods0
_test_methods0:
.long 12
.long 1
.ifdef BAD_NEGATIVE_CSTRING_SYMBOL_ADDEND
.long _external_suffix - 7
.else
.ifdef BAD_OVERSIZED_CSTRING_SYMBOL_ADDEND
.long _external_suffix + 100
.else
.long _external_suffix
.endif
.endif
.long 0
.long 0

.globl _test_category1
_test_category1:
.long .Lcategory1_name
.long _OBJC_CLASS_$_Missing
.long _test_methods1
.long 0
.long 0
.long 0
.long 0
.long 32

.globl _test_methods1
_test_methods1:
.long 12
.long 1
.long _external_suffix
.long 0
.long 0

.section __TEXT,__objc_classname,cstring_literals
.Lcategory0_name:
.asciz "LocalCategory"
.Lcategory1_name:
.asciz "OtherCategory"
.subsections_via_symbols

#--- provider.s
.section __TEXT,__objc_methname,cstring_literals
.Lprefix_name:
.ascii "prefix"
.globl _external_suffix
_external_suffix:
.asciz "fix"
.subsections_via_symbols
