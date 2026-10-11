// RUN: %clang_cc1 -triple m68k-next-nextstep -fobjc-runtime=macosx-fragile-10.5 -emit-llvm -o - %s | FileCheck %s --check-prefix=NEXTSTEP-EMPTY
// RUN: %clang_cc1 -triple i386-apple-darwin9 -fobjc-runtime=macosx-fragile-10.5 -emit-llvm -o - %s | FileCheck %s --check-prefix=DARWIN-EMPTY
// RUN: %clang_cc1 -triple m68k-next-nextstep -fobjc-runtime=macosx-fragile-10.5 -DSELECTOR_ONLY -emit-llvm -o - %s | FileCheck %s --check-prefix=NEXTSTEP-SELECTOR
// RUN: %clang_cc1 -triple i386-apple-darwin9 -fobjc-runtime=macosx-fragile-10.5 -DSELECTOR_ONLY -emit-llvm -o - %s | FileCheck %s --check-prefix=DARWIN-SELECTOR

// The NeXTSTEP runtime walks every module and dereferences its symtab, even
// when a translation unit defines no classes or categories. Keep an empty
// symbol table for those modules. Selector-only modules still need their
// separate __message_refs section as well as a non-null module symtab.
// NEXTSTEP-EMPTY: @OBJC_SYMBOLS = private global { i32, ptr, i16, i16, [0 x ptr] } zeroinitializer, section "__OBJC,__symbols,regular,no_dead_strip", align 2
// NEXTSTEP-EMPTY: @OBJC_MODULES = private global %struct._objc_module { i32 7, i32 16, ptr @OBJC_CLASS_NAME_, ptr @OBJC_SYMBOLS }, section "__OBJC,__module_info,regular,no_dead_strip", align 2
// DARWIN-EMPTY-NOT: @OBJC_SYMBOLS =
// DARWIN-EMPTY: @OBJC_MODULES = private global %struct._objc_module { i32 7, i32 16, ptr @OBJC_CLASS_NAME_, ptr null }, section "__OBJC,__module_info,regular,no_dead_strip", align 4

// NEXTSTEP-SELECTOR: @OBJC_SELECTOR_REFERENCES_ = private externally_initialized global ptr @OBJC_METH_VAR_NAME_, section "__OBJC,__message_refs,literal_pointers,no_dead_strip", align 2
// NEXTSTEP-SELECTOR: @OBJC_SYMBOLS = private global { i32, ptr, i16, i16, [0 x ptr] } zeroinitializer, section "__OBJC,__symbols,regular,no_dead_strip", align 2
// NEXTSTEP-SELECTOR: @OBJC_MODULES = private global %struct._objc_module { i32 7, i32 16, ptr @OBJC_CLASS_NAME_, ptr @OBJC_SYMBOLS }, section "__OBJC,__module_info,regular,no_dead_strip", align 2
// DARWIN-SELECTOR: @OBJC_SELECTOR_REFERENCES_ = private externally_initialized global ptr @OBJC_METH_VAR_NAME_, section "__OBJC,__message_refs,literal_pointers,no_dead_strip", align 4
// DARWIN-SELECTOR-NOT: @OBJC_SYMBOLS =
// DARWIN-SELECTOR: @OBJC_MODULES = private global %struct._objc_module { i32 7, i32 16, ptr @OBJC_CLASS_NAME_, ptr null }, section "__OBJC,__module_info,regular,no_dead_strip", align 4

#if defined(SELECTOR_ONLY)
@interface SelectorOnlyProbe
- (void)ping;
@end
void sendSelector(id object) {
  [object ping];
}
#else
void emptyTranslationUnit(void) {}
#endif
