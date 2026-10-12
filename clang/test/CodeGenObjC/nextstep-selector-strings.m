// RUN: %clang_cc1 -triple m68k-next-nextstep -fobjc-runtime=macosx-fragile-10.5 -emit-llvm -o - %s | FileCheck %s --check-prefix=NEXTSTEP
// RUN: %clang_cc1 -triple i386-apple-darwin9 -fobjc-runtime=macosx-fragile-10.5 -emit-llvm -o - %s | FileCheck %s --check-prefix=DARWIN-FRAGILE
// RUN: %clang_cc1 -triple x86_64-apple-darwin20 -fobjc-runtime=macosx-10.14 -emit-llvm -o - %s | FileCheck %s --check-prefix=DARWIN-NONFRAGILE

// The original NeXT runtime gets method selector strings from __selector_strs.
// Darwin's fragile ABI keeps its historical __cstring pool, while Darwin's
// non-fragile ABI uses __objc_methname and selector references.
// NEXTSTEP: @OBJC_METH_VAR_NAME_ = private unnamed_addr constant [5 x i8] c"ping\00", section "__OBJC,__selector_strs,cstring_literals"
// NEXTSTEP: @OBJC_SELECTOR_REFERENCES_ = private externally_initialized global ptr @OBJC_METH_VAR_NAME_, section "__OBJC,__message_refs,literal_pointers,no_dead_strip"
// DARWIN-FRAGILE: @OBJC_METH_VAR_NAME_ = private unnamed_addr constant [5 x i8] c"ping\00", section "__TEXT,__cstring,cstring_literals"
// DARWIN-FRAGILE: @OBJC_SELECTOR_REFERENCES_ = private externally_initialized global ptr @OBJC_METH_VAR_NAME_, section "__OBJC,__message_refs,literal_pointers,no_dead_strip"
// DARWIN-NONFRAGILE: @OBJC_METH_VAR_NAME_ = private unnamed_addr constant [5 x i8] c"ping\00", section "__TEXT,__objc_methname,cstring_literals"
// DARWIN-NONFRAGILE: @OBJC_SELECTOR_REFERENCES_ = internal externally_initialized global ptr @OBJC_METH_VAR_NAME_, section "__DATA,__objc_selrefs,literal_pointers,no_dead_strip"

@interface SelectorSectionProbe
- (void)ping;
@end

void sendSelector(id object) {
  [object ping];
}
